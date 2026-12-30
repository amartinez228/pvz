"""Extract zero-halo straight-alpha PNG cutouts from the 2x2 redesigned hybrid art sheets.

Outputs 8 clean straight-alpha parts under blender_assets/source_parts/hybrids/:
  - head_pea_sunflower.png
  - head_cherry_shooter.png
  - head_cherry_gatling.png
  - head_peashooter_zombie.png
  - base_leaves_sun_pea.png
  - base_leaves_cherry_fusion.png
  - stem_sun_pea.png
  - torso_peashooter_zombie.png

Run:
  python tools/blender/extract_hybrid_parts.py
"""

from __future__ import annotations

import argparse
import os
from collections import deque
from pathlib import Path
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_SOURCE_DIR = Path(os.environ.get("PVZ_ART_SHEETS_DIR", str(REPO_ROOT / "blender_assets" / "raw_sheets")))
HEADS_SHEET_NAME = "pvz_fusion_heads_spritesheet_1798616903148.jpg"
PARTS_SHEET_NAME = "pvz_modular_parts_sheet_2_1798616927469.jpg"
OUT_DIR = REPO_ROOT / "blender_assets" / "source_parts" / "hybrids"


def _is_magenta_bg(r: int, g: int, b: int) -> bool:
    """Detect pure magenta (#FF00FF) and JPEG-compressed magenta edge/pocket pixels."""
    # Pure magenta has high R, high B, very low G
    magenta_score = min(r, b) - g
    if magenta_score > 72 and r > 120 and b > 120 and abs(r - b) < 80:
        return True
    if magenta_score > 50 and r > 165 and b > 155 and g < 115:
        return True
    return False


def _remove_magenta_and_despill(quad: Image.Image) -> Image.Image:
    rgba = quad.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()

    # Step 1: Remove exterior + interior pure magenta pixels (none of our art contains magenta!)
    bg = [[False] * w for _ in range(h)]
    q: deque[tuple[int, int]] = deque()
    # Seed border pixels + any unmistakably pure magenta interior pockets
    for y in range(h):
        for x in range(w):
            r, g, b, _a = px[x, y]
            on_edge = (x == 0 or y == 0 or x == w - 1 or y == h - 1)
            pure_pocket = (r > 165 and b > 155 and g < 85 and abs(r - b) < 70)
            if (on_edge and _is_magenta_bg(r, g, b)) or pure_pocket:
                bg[y][x] = True
                q.append((x, y))

    while q:
        cx, cy = q.popleft()
        for dy in (-1, 0, 1):
            ny = cy + dy
            if ny < 0 or ny >= h:
                continue
            for dx in (-1, 0, 1):
                nx = cx + dx
                if nx < 0 or nx >= w or bg[ny][nx]:
                    continue
                r, g, b, _a = px[nx, ny]
                if _is_magenta_bg(r, g, b):
                    bg[ny][nx] = True
                    q.append((nx, ny))

    for y in range(h):
        for x in range(w):
            if bg[y][x]:
                px[x, y] = (0, 0, 0, 0)

    # Step 2: Soft alpha + chroma despill along 2px boundary touching background
    for _pass in range(2):
        updates: list[tuple[int, int, tuple[int, int, int, int]]] = []
        for y in range(h):
            for x in range(w):
                r, g, b, a = px[x, y]
                if a == 0:
                    continue
                touches_bg = False
                for dy in (-1, 0, 1):
                    ny = y + dy
                    if 0 <= ny < h:
                        for dx in (-1, 0, 1):
                            nx = x + dx
                            if 0 <= nx < w and px[nx, ny][3] < 40:
                                touches_bg = True
                                break
                    if touches_bg:
                        break
                if not touches_bg:
                    continue
                # Magenta excess on anti-aliased fringe
                m_excess = min(r, b) - g
                if m_excess > 38 and b > g + 22:
                    if m_excess > 72:
                        updates.append((x, y, (0, 0, 0, 0)))
                    else:
                        # Despill magenta tint back toward neutral dark outline & soften edge alpha
                        t = (m_excess - 38.0) / 34.0
                        new_a = int(max(0, min(255, a * (1.0 - t * 0.72))))
                        new_b = min(b, int(g + (b - g) * 0.25))
                        new_r = min(r, int(max(g, r * 0.65)))
                        updates.append((x, y, (new_r, g, new_b, new_a)))
        for x, y, val in updates:
            px[x, y] = val

    # Step 3: Keep only meaningful connected components (drop stray JPEG dust < 40 px)
    visited = [[False] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            if visited[y][x] or px[x, y][3] == 0:
                continue
            comp: list[tuple[int, int]] = []
            cq: deque[tuple[int, int]] = deque([(x, y)])
            visited[y][x] = True
            while cq:
                cx, cy = cq.popleft()
                comp.append((cx, cy))
                for dy in (-1, 0, 1):
                    ny = cy + dy
                    if 0 <= ny < h:
                        for dx in (-1, 0, 1):
                            nx = cx + dx
                            if 0 <= nx < w and not visited[ny][nx] and px[nx, ny][3] > 0:
                                visited[ny][nx] = True
                                cq.append((nx, ny))
            if len(comp) < 40:
                for cx, cy in comp:
                    px[cx, cy] = (0, 0, 0, 0)

    return rgba


def _dilate_alpha_rgb(img: Image.Image, passes: int = 4) -> Image.Image:
    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()
    for _ in range(passes):
        updates: list[tuple[int, int, tuple[int, int, int, int]]] = []
        for y in range(h):
            for x in range(w):
                if px[x, y][3] > 0:
                    continue
                rs = gs = bs = cnt = 0
                for dy in (-1, 0, 1):
                    ny = y + dy
                    if 0 <= ny < h:
                        for dx in (-1, 0, 1):
                            nx = x + dx
                            if 0 <= nx < w and px[nx, ny][3] > 0:
                                nr, ng, nb, _ = px[nx, ny]
                                rs += nr
                                gs += ng
                                bs += nb
                                cnt += 1
                if cnt > 0:
                    updates.append((x, y, (rs // cnt, gs // cnt, bs // cnt, 0)))
        for x, y, val in updates:
            px[x, y] = val
    return rgba


def _trim_sun_pea_back_stub(img: Image.Image) -> Image.Image:
    """Cleanly remove the tiny stray stem stub sticking out the bottom-left of Sun-Pea head
    so it mounts neatly onto stem_sun_pea in Blender!"""
    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()
    # Bottom-left green leaf stub sits at x < 0.22*w and y > 0.72*h (greenish pixels outside golden petals)
    for y in range(int(h * 0.70), h):
        for x in range(0, int(w * 0.24)):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            # Golden petals have r > g + 15 and r > 170; green stub has g >= r - 15 or dark green outline
            is_golden_petal = (r > 175 and r > g + 16)
            if not is_golden_petal:
                px[x, y] = (0, 0, 0, 0)
    return rgba


def extract_sheet(sheet_path: Path, names: tuple[str, str, str, str], target_max_dim: int = 340) -> None:
    src = Image.open(sheet_path).convert("RGBA")
    w, h = src.size
    hw, hh = w // 2, h // 2
    quads = [
        (names[0], (0, 0, hw, hh)),
        (names[1], (hw, 0, w, hh)),
        (names[2], (0, hh, hw, h)),
        (names[3], (hw, hh, w, h)),
    ]
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for name, box in quads:
        crop = src.crop(box)
        clean = _remove_magenta_and_despill(crop)
        if name == "head_pea_sunflower":
            clean = _trim_sun_pea_back_stub(clean)
        bbox = clean.getbbox()
        if bbox is None:
            raise RuntimeError(f"Empty cutout extracted for {name}")
        x0 = max(0, bbox[0] - 4)
        y0 = max(0, bbox[1] - 4)
        x1 = min(clean.width, bbox[2] + 4)
        y1 = min(clean.height, bbox[3] + 4)
        tight = clean.crop((x0, y0, x1, y1))
        # Downsample cleanly to crisp ~320-340px studio cutout size matching existing parts
        scale = min(1.0, target_max_dim / float(max(tight.width, tight.height)))
        if scale < 1.0:
            nw = max(1, int(round(tight.width * scale)))
            nh = max(1, int(round(tight.height * scale)))
            tight = tight.resize((nw, nh), Image.Resampling.LANCZOS)
        tight = _dilate_alpha_rgb(tight, passes=4)
        out_path = OUT_DIR / f"{name}.png"
        tight.save(out_path)
        print(f"[EXTRACTED] {name:28s} -> {tight.size}")


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--source-dir", type=Path, default=DEFAULT_SOURCE_DIR, help="Directory containing raw 2x2 art sheets")
    args = p.parse_args()
    extract_sheet(
        args.source_dir / HEADS_SHEET_NAME,
        ("head_pea_sunflower", "head_cherry_shooter", "head_cherry_gatling", "head_peashooter_zombie"),
        target_max_dim=340,
    )
    extract_sheet(
        args.source_dir / PARTS_SHEET_NAME,
        ("base_leaves_sun_pea", "base_leaves_cherry_fusion", "stem_sun_pea", "torso_peashooter_zombie"),
        target_max_dim=320,
    )


if __name__ == "__main__":
    main()
