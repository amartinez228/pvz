# PvZ Fusion — Blender 5.3 Cutout Animation & Sprite Pipeline (24-Character Roster)

All **24 characters** (**5 base plants**, **12 true 50/50 plant fusions**, **2 core zombies**, and **5 true 50/50 hybrid zombies**) are self-contained **Blender 5.3.1** `.blend` files with packed PvZ2 painted cutout textures, color-coded Armature controls, Blender 5.3 Slotted Actions, and an automated Godot 4.3 sprite-sheet exporter.

## Quick Review in Blender 5.3

1. **Watch the 13 newest Wave 2 fusions up close:** Open [`wave2_fusions_showcase.blend`](wave2_fusions_showcase.blend) in Blender 5.3 and press **Spacebar**.
2. **Watch all 24 characters together:** Open [`master_review_showcase.blend`](master_review_showcase.blend) in Blender 5.3 and press **Spacebar** (240-frame looping NLA showcase on the Modern Day lawn).
3. **Inspect or edit any individual rig** under `rigs/`:
   - **Base Plants (5):** `peashooter.blend`, `sunflower.blend`, `wall_nut.blend`, `potato_mine.blend`, `cherry_bomb.blend`
   - **Classic 50/50 Fusions (3):** `pea_sunflower.blend`, `cherry_shooter.blend`, `cherry_gatling.blend`
   - **Wave 2 Plant Fusions (9):** `pea_nut.blend`, `cherry_nut.blend`, `sun_nut.blend`, `super_sun_nut.blend`, `potato_nut.blend`, `pea_mine.blend`, `twin_sun_pea.blend`, `cherry_pea_nut.blend`, `obsidian_wall_nut.blend`
   - **Core & 50/50 Hybrid Zombies (7):** `normal_zombie.blend`, `bucket_zombie.blend`, `peashooter_zombie.blend`, `cherry_shooter_zombie.blend`, `wall_nut_zombie.blend`, `bucket_nut_zombie.blend`, `sun_nut_zombie.blend`
4. **Switch animations inside an individual `.blend`:** Open **Dope Sheet → Action Editor**, pick any `<id>__<Action>` clip, and press **Spacebar**.

## Re-Exporting After You Edit a `.blend` File

```powershell
# Export from your edited .blend files (does NOT overwrite manual .blend edits):
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup --python tools/blender/export_spritesheets.py
python tools/blender/pack_and_preview.py
```

To regenerate all 24 rigs from scratch (pass `-Force` only when intentionally rebuilding `.blend` files):

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/blender/build_all_pilot.ps1 -Force
```
