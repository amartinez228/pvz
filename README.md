# PvZ Fusion Remake (Godot 4 — iOS & Windows Playable Demo)

An original, strictly data-driven recreation of **Plants vs. Zombies Fusion** (modeled on reverse-engineered PvZ Fusion 4.2 mechanics) styled with **Plants vs. Zombies 2** visual polish, widescreen layout, and snappy game feel — built in **Godot 4.3+ / 4.4** (strictly statically typed GDScript, Mobile renderer) targeting **iPhone (iOS Landscape, 60 FPS)** plus a standalone **Windows desktop demo** exported directly from the same project.

## Play the Windows Demo Right Now

- **One-click launcher**: Double-click [`Play_PvZ_Fusion_Demo.bat`](Play_PvZ_Fusion_Demo.bat) at the repository root (runs `windows_demo\PvZ_Fusion_Demo.exe` if built, or falls back to portable `tools\godot\Godot_v4.3-stable_win64.exe --path pvz_fusion_godot`).
- **Standalone EXE**: Launch `windows_demo\PvZ_Fusion_Demo.exe` directly on Windows (built via `tools/verify_pvz_fusion.ps1 -BuildWindows`).
- **Controls**: Tap/click a seed packet and tap a tile (or drag directly from a seed packet onto a tile) to plant or fuse; tap or swipe across sun orbs to collect; use **Shovel** to dig up plants, **1x / 2x Speed** (`Engine.time_scale = 2.0`) to accelerate waves, **Almanac** to inspect discovered recipes & stats, and **Levels (1-5)** to jump between Adventure stages.

## Milestone Status (Phases 0–4 Complete)

- **Phase 0 (Reverse Engineering `PC_PVZ-Fusion-4.2`)**: Complete & verified ([`docs/evidence/code_analysis.md`](docs/evidence/code_analysis.md), [`docs/evidence/asset_analysis.md`](docs/evidence/asset_analysis.md)).
- **Phase 1 (Godot 4 Architecture, Typed Schemas, `EventBus`, `FusionRegistry`, `GameDataLoader`)**: Complete & hardened ([`docs/phase1_architecture.md`](docs/phase1_architecture.md)).
- **Phase 2 (5×9 Grid, Sun Economy, Fusion Engine, Modular Behaviors & Touch/Mouse Controls)**: Complete — 24 modular behavior scripts (`scripts/behaviors/`), 60 Hz deterministic per-lane `LaneSimulator`, symmetric fusions with `FULL_HEAL` & directional `on_fuse_event` (`cherry_explode_1800`, `preserve_arm_timer`), tap/swipe sun orbs, and 5 lane lawnmowers.
- **Phase 3 (PvZ2 Visuals, Cutout Rigs, Shaders, `GPUParticles2D`, Procedural Audio, HUD & Fusion Almanac)**: Complete — distinct layered cutout `Node2D` rigs for all 16 plants & 8 zombies (ready to swap in `Skeleton2D` + `Polygon2D`), Vulkan/Metal-portable `_Brightness` hit-flash & golden fusion shaders, 10 `GPUParticles2D` VFX scenes, 20 procedural WAV SFX cues, iOS `SafeAreaContainer`, decoupled `CanvasLayer` PvZ2 HUD, and tabbed **Fusion Almanac** (`user://almanac_save.json`).
- **Phase 4 (Adventure Levels 1–5 & Windows/iOS Export)**: Complete — all 5 Adventure Levels (`10/10/10/20/20` waves, Flags @ W10/W20, dynamic weighted-HP wave advancement, Conehead, Buckethead, Polevaulter, and Hybrid Peashooter / Wall-nut / Cherry-Nut Zombies).

## Verify & Rebuild Locally (Godot 4.3-stable)

If `tools/godot/` is not present locally, download `Godot_v4.3-stable_win64.exe.zip` and `Godot_v4.3-stable_export_templates.tpz` from [Godot 4.3-stable Releases](https://github.com/godotengine/godot/releases/tag/4.3-stable) and extract into `tools/godot/` (and templates into `tools/godot/templates/`).

```powershell
# Isolated import + all 10 headless validation suites + main.tscn smoke (0 errors, 0 warnings)
powershell.exe -NoProfile -File tools/verify_pvz_fusion.ps1

# Also export & smoke-test standalone windows_demo/PvZ_Fusion_Demo.exe
powershell.exe -NoProfile -File tools/verify_pvz_fusion.ps1 -BuildWindows
```

## Exporting to iPhone (Xcode on macOS)

1. Open `pvz_fusion_godot/` in **Godot 4.3-stable** on macOS with the matching iOS export templates installed.
2. In **Project → Export → iOS**, fill in your Apple Developer Team ID (`application/app_store_team_id`) and confirm `application/bundle_identifier` (`com.pvzfusion.remake`).
3. Export to `ios_demo/PvZ_Fusion_iOS.xcodeproj` (`export_project_only=true` is preconfigured in `pvz_fusion_godot/export_presets.cfg`), open in Xcode, sign, and deploy to an iPhone in Landscape orientation.
