"""Prepare clean layered 2D cutout PNG parts for the Blender pilot cast.

Outputs segmented, edge-dilated straight-alpha PNGs under:
  blender_assets/source_parts/{cherry_bomb,potato_mine,wall_nut}/

Run:
  python tools/blender/prepare_cutout_parts.py
"""

from __future__ import annotations

import math
from collections import deque
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

REPO_ROOT = Path(__file__).resolve().parents[2]
ART_ROOT = REPO_ROOT / "pvz_fusion_godot" / "assets" / "art"
OUT_ROOT = REPO_ROOT / "blender_assets" / "source_parts"


def dilate_alpha_rgb(img: Image.Image, passes: int = 4) -> Image.Image:
    """Propagate RGB colors from opaque boundary pixels into zero-alpha neighbors
    to prevent dark/white fringing during linear filtering in Blender/Godot."""
    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()
    for _ in range(passes):
        updates: list[tuple[int, int, tuple[int, int, int, int]]] = []
        for y in range(h):
            for x in range(w):
                r, g, b, a = px[x, y]
                if a > 0:
                    continue
                rs = gs = bs = cnt = 0
                for dy in (-1, 0, 1):
                    ny = y + dy
                    if ny < 0 or ny >= h:
                        continue
                    for dx in (-1, 0, 1):
                        if dx == 0 and dy == 0:
                            continue
                        nx = x + dx
                        if nx < 0 or nx >= w:
                            continue
                        nr, ng, nb, na = px[nx, ny]
                        if na > 0:
                            rs += nr
                            gs += ng
                            bs += nb
                            cnt += 1
                if cnt > 0:
                    updates.append((x, y, (rs // cnt, gs // cnt, bs // cnt, 0)))
        for x, y, val in updates:
            px[x, y] = val
    return rgba


def keep_largest_components(img: Image.Image, min_size: int = 120) -> Image.Image:
    """Drop tiny stray speckles (< min_size pixels) from a segmented RGBA layer."""
    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()
    visited = [[False] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            if visited[y][x] or px[x, y][3] == 0:
                continue
            comp: list[tuple[int, int]] = []
            q: deque[tuple[int, int]] = deque([(x, y)])
            visited[y][x] = True
            while q:
                cx, cy = q.popleft()
                comp.append((cx, cy))
                for dy in (-1, 0, 1):
                    ny = cy + dy
                    if ny < 0 or ny >= h:
                        continue
                    for dx in (-1, 0, 1):
                        nx = cx + dx
                        if nx < 0 or nx >= w or visited[ny][nx]:
                            continue
                        if px[nx, ny][3] > 0:
                            visited[ny][nx] = True
                            q.append((nx, ny))
            if len(comp) < min_size:
                for cx, cy in comp:
                    px[cx, cy] = (0, 0, 0, 0)
    return rgba


def crop_with_pad(img: Image.Image, pad: int = 4) -> tuple[Image.Image, tuple[int, int, int, int]]:
    bbox = img.getbbox()
    if bbox is None:
        return img, (0, 0, img.width, img.height)
    x0 = max(0, bbox[0] - pad)
    y0 = max(0, bbox[1] - pad)
    x1 = min(img.width, bbox[2] + pad)
    y1 = min(img.height, bbox[3] + pad)
    cropped = img.crop((x0, y0, x1, y1))
    return dilate_alpha_rgb(cropped, passes=4), (x0, y0, x1, y1)


def prepare_cherry_bomb() -> dict[str, tuple[int, int, int, int]]:
    """Segment cherry_bomb.png (320x320) cleanly into stems, left cherry, and right cherry."""
    src = Image.open(ART_ROOT / "plants" / "cherry_bomb.png").convert("RGBA")
    w, h = src.size
    sp = src.load()

    # Step 1: Identify green stem/leaf pixels, then dilate by 3px to grab their dark outlines ONLY!
    green_mask = [[False] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            r, g, b, a = sp[x, y]
            if a > 20 and (g > r + 14 or (g > 82 and r < 125 and b < 85)):
                green_mask[y][x] = True

    stem_mask = [[False] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            if sp[x, y][3] == 0:
                continue
            if green_mask[y][x]:
                stem_mask[y][x] = True
                continue
            # Dark outline immediately touching green stem/leaf pixels
            r, g, b, a = sp[x, y]
            is_red_cherry = (r > g + 35 and r > 110)
            if not is_red_cherry and y < 186:
                found = False
                for dy in range(-3, 4):
                    ny = y + dy
                    if 0 <= ny < h:
                        for dx in range(-3, 4):
                            nx = x + dx
                            if 0 <= nx < w and green_mask[ny][nx]:
                                found = True
                                break
                    if found:
                        break
                if found:
                    stem_mask[y][x] = True

    stems = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    left = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    right = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    stp, lp, rp = stems.load(), left.load(), right.load()

    for y in range(h):
        for x in range(w):
            r, g, b, a = sp[x, y]
            if a == 0:
                continue
            if stem_mask[y][x]:
                stp[x, y] = (r, g, b, a)
                continue
            # Ignore anything above the cherry domes (only stems live above y=144)
            if y < 144:
                continue

            dl = ((x - 104.0) / 72.0) ** 2 + ((y - 232.0) / 69.0) ** 2
            dr = ((x - 216.0) / 68.0) ** 2 + ((y - 208.0) / 65.0) ** 2
            if dl <= 1.03:
                lp[x, y] = (r, g, b, a)
            if dr <= 1.04 and dl > 0.88:
                rp[x, y] = (r, g, b, a)
            elif dl > 1.03 and dr > 1.04:
                if dl <= dr:
                    lp[x, y] = (r, g, b, a)
                else:
                    rp[x, y] = (r, g, b, a)

    # Gently fill the narrow overlap crescent on right cherry (behind left cherry)
    fill_layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(fill_layer).ellipse((152, 152, 276, 266), fill=(182, 20, 26, 255))
    fp = fill_layer.load()
    for y in range(h):
        for x in range(w):
            if rp[x, y][3] == 0 and fp[x, y][3] > 0:
                dl = ((x - 104.0) / 73.0) ** 2 + ((y - 232.0) / 70.0) ** 2
                if dl <= 1.03 and x >= 152:
                    t = max(0.0, min(1.0, (x - 152.0) / 24.0))
                    rp[x, y] = (int(128 + 62 * t), int(12 + 12 * t), int(18 + 10 * t), 255)

    # Smoothly patch tiny top stem-dimples on both cherries so tilting them shows zero notch
    for y in range(160, 186):
        for x in range(96, 124):
            if lp[x, y][3] == 0 and ((x - 104.0) / 68.0) ** 2 + ((y - 232.0) / 66.0) ** 2 <= 0.96:
                lp[x, y] = (146, 18, 24, 255)
    for y in range(140, 174):
        for x in range(178, 212):
            if rp[x, y][3] == 0 and ((x - 216.0) / 64.0) ** 2 + ((y - 208.0) / 62.0) ** 2 <= 0.96:
                rp[x, y] = (156, 20, 26, 255)

    stems = keep_largest_components(stems, min_size=150)
    left = keep_largest_components(left, min_size=500)
    right = keep_largest_components(right, min_size=500)

    out_dir = OUT_ROOT / "cherry_bomb"
    out_dir.mkdir(parents=True, exist_ok=True)
    boxes: dict[str, tuple[int, int, int, int]] = {}
    for name, img in (("cherry_stems", stems), ("cherry_left", left), ("cherry_right", right)):
        cimg, box = crop_with_pad(img, pad=4)
        cimg.save(out_dir / f"{name}.png")
        boxes[name] = box
    return boxes


def prepare_potato_mine() -> dict[str, tuple[int, int, int, int]]:
    """Segment potato_mine.png (320x320) cleanly into dirt collar, potato dome, antenna & glow."""
    src = Image.open(ART_ROOT / "plants" / "potato_mine.png").convert("RGBA")
    w, h = src.size
    sp = src.load()

    dirt = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    body = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ant = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    dp, bp, ap = dirt.load(), body.load(), ant.load()

    # Exact regions on potato_mine.png (320x320):
    # - Antenna red bulb + curved metallic stalk: y < 138, plus stalk base inside x in [139, 169], y in [138, 152]
    # - Potato dome: tan ellipse centered ~(161, 218), smile safely inside x in [175, 240], y in [215, 252]
    # - Dirt collar: wraps below y = 252 (center) curving up around outer cheeks (x < 68 or x > 252)
    for y in range(h):
        for x in range(w):
            r, g, b, a = sp[x, y]
            if a == 0:
                continue

            # 1. Antenna bulb & grey metallic stalk (exclude warm tan dome pixels touching base)
            is_tan_skin = (r > 170 and g > 125 and (r - b) > 45)
            if y < 136 or (136 <= y <= 151 and 140 <= x <= 168 and not is_tan_skin):
                ap[x, y] = (r, g, b, a)
                continue

            # 2. Compute smooth U-shaped rim separating potato dome from dark earthy brown dirt clods
            nx = (x - 161.0) / 108.0
            rim_y = 258.0 - 40.0 * (nx * nx)
            is_outer_side = (x < 64) or (x > 258)
            is_smile_zone = (176 <= x <= 238 and 214 <= y <= 249)
            is_dirt_color = (r < 176 and g < 126 and b < 80)

            if not is_smile_zone and (is_dirt_color and (y >= rim_y - 12 or (is_outer_side and y >= 200))):
                dp[x, y] = (r, g, b, a)
            elif not is_smile_zone and y >= 264:
                dp[x, y] = (r, g, b, a)
            else:
                bp[x, y] = (r, g, b, a)

    # Smoothly patch the tiny antenna socket on top of potato_body (x=140..168, y=139..153)
    # so popping/tilting the antenna reveals a seamless rounded potato crown!
    for y in range(138, 155):
        for x in range(139, 170):
            if bp[x, y][3] == 0:
                # Dome top ellipse check
                de_top = ((x - 161.0) / 98.0) ** 2 + ((y - 224.0) / 85.0) ** 2
                if de_top <= 0.99:
                    if de_top > 0.92:
                        bp[x, y] = (92, 54, 24, 255)  # matching warm outline
                    else:
                        bp[x, y] = (232, 198, 134, 255)  # matching top highlight tan

    # Smoothly extend lower belly of potato_body behind the front dirt collar so PopUp rises cleanly!
    body_fill = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(body_fill).ellipse((65, 142, 257, 294), fill=(198, 152, 92, 255))
    bfp = body_fill.load()
    for y in range(218, 292):
        for x in range(64, 258):
            if bp[x, y][3] == 0 and bfp[x, y][3] > 0:
                t = max(0.0, min(1.0, (y - 242.0) / 50.0))
                bp[x, y] = (int(208 - 54 * t), int(162 - 50 * t), int(100 - 38 * t), 255)

    # Keep small scattered dirt pebbles in dirt layer (min_size=12), clean body & antenna strictly
    dirt = keep_largest_components(dirt, min_size=12)
    body = keep_largest_components(body, min_size=400)
    ant = keep_largest_components(ant, min_size=200)

    # Soft beacon glow PNG for ArmedIdle pulse
    glow = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    gp = glow.load()
    for y in range(128):
        for x in range(128):
            dist = math.hypot(x - 64.0, y - 64.0) / 62.0
            if dist < 1.0:
                falloff = (1.0 - dist) ** 2.2
                gp[x, y] = (255, int(75 + 150 * (1.0 - dist)), int(45 + 120 * max(0.0, 0.5 - dist)), int(235 * falloff))

    out_dir = OUT_ROOT / "potato_mine"
    out_dir.mkdir(parents=True, exist_ok=True)
    boxes: dict[str, tuple[int, int, int, int]] = {}
    for name, img in (("potato_dirt", dirt), ("potato_body", body), ("potato_antenna", ant)):
        cimg, box = crop_with_pad(img, pad=4)
        cimg.save(out_dir / f"{name}.png")
        boxes[name] = box
    glow.save(out_dir / "potato_glow.png")
    boxes["potato_glow"] = (0, 0, 128, 128)
    return boxes


def prepare_wall_nut_blink() -> tuple[int, int, int, int]:
    """Create a clean painted closed-eyelid cutout aligned to wall_nut.png (320x320)."""
    src = Image.open(ART_ROOT / "plants" / "wall_nut.png").convert("RGBA")
    w, h = src.size
    lids = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(lids)

    sp = src.load()
    left_pts: list[tuple[int, int]] = []
    right_pts: list[tuple[int, int]] = []
    for y in range(60, 165):
        for x in range(85, 250):
            r, g, b, a = sp[x, y]
            if a > 200 and r > 228 and g > 222 and b > 210:
                if x < 168:
                    left_pts.append((x, y))
                else:
                    right_pts.append((x, y))

    skin_col = (206, 146, 78, 255)
    outline_col = (84, 48, 20, 255)
    for pts in (left_pts, right_pts):
        if not pts:
            continue
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        x0, x1 = min(xs) - 3, max(xs) + 3
        y0, y1 = min(ys) - 3, max(ys) + 3
        draw.ellipse((x0, y0, x1, y1), fill=skin_col)
        cy = (y0 + y1) // 2 + 2
        draw.arc((x0 + 1, cy - 8, x1 - 1, cy + 8), start=10, end=170, fill=outline_col, width=4)

    lids = lids.filter(ImageFilter.GaussianBlur(radius=0.4))
    out_dir = OUT_ROOT / "wall_nut"
    out_dir.mkdir(parents=True, exist_ok=True)
    cimg, box = crop_with_pad(lids, pad=4)
    cimg.save(out_dir / "wall_nut_blink.png")
    return box


def main() -> None:
    OUT_ROOT.mkdir(parents=True, exist_ok=True)
    cb_boxes = prepare_cherry_bomb()
    pm_boxes = prepare_potato_mine()
    wn_box = prepare_wall_nut_blink()
    print("Prepared cherry_bomb:", cb_boxes)
    print("Prepared potato_mine:", pm_boxes)
    print("Prepared wall_nut blink:", wn_box)


if __name__ == "__main__":
    main()
