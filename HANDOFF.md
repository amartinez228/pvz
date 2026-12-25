# Project Handoff — PvZ Fusion Remake (Phases 0–4 Complete)

> **Status**: **Phases 0–4 and the standalone Windows playable demo are COMPLETE and verified** (`tools/verify_pvz_fusion.ps1 -BuildWindows`: **14/14 PASS, 0 errors, 0 warnings, 0 leaks**, plus live Vulkan Mobile GPU visual inspection and a 3-bundle high-reasoning Codex CLI audit with all 13 release blockers fixed).

---

## 1. Completed Deliverables

| Phase | Status | Key Files |
|---|---|---|
| **Phase 0: Reverse Engineering (`PC_PVZ-Fusion-4.2`)** | **100% DONE** | `docs/evidence/code_analysis.md`, `docs/evidence/asset_analysis.md`, `docs/evidence/raw_code/`, `docs/evidence/raw_assets/` |
| **Phase 1: Schemas, `EventBus`, `FusionRegistry`, Loader** | **100% DONE** | `docs/phase1_architecture.md`, `pvz_fusion_godot/project.godot`, `scripts/resources/*`, `scripts/autoload/*`, `scripts/data/*` |
| **Phase 2: 5×9 Grid, Simulator, Behaviors, Fusion Engine, Touch/Mouse** | **100% DONE** | `scripts/gameplay/{lawn_grid,lane_simulator,touch_input_controller,wave_manager,lawn_controller,main_controller,plant_entity,zombie_entity,projectile_entity,sun_orb,lawn_mower}.gd`, `scripts/behaviors/*` (24 modular scripts), `scenes/world/{lawn,main}.tscn` |
| **Phase 3: PvZ2 Visuals, Rigs, Shaders, VFX, SFX, HUD & Almanac** | **100% DONE** | `assets/shaders/{hit_flash,fusion_aura}.gdshader`, `scripts/visuals/*`, `scripts/vfx/*`, `scenes/vfx/*.tscn` (10 `GPUParticles2D` scenes), `scripts/ui/*`, `scenes/ui/{hud,seed_packet,fusion_almanac,level_select_overlay}.tscn` |
| **Phase 4: Adventure Levels 1–5 & Windows/iOS Packaging** | **100% DONE** | `data/game_data.json` (7 projectiles, 16 plants, 11 symmetric recipes, 8 zombies incl. 3 hybrids, Levels 1–5), `export_presets.cfg`, `Play_PvZ_Fusion_Demo.bat`, `tools/verify_pvz_fusion.ps1`, local `windows_demo/PvZ_Fusion_Demo.exe` |

---

## 2. How to Extend the Game (Data-Driven Expansion)

Adding new plants, fusions, zombies, or levels requires **zero edits to `LawnGrid`, `LaneSimulator`, or `WaveManager`**:
1. **New Plant / Fusion**: Add an entry to `plants` and `recipes` in `pvz_fusion_godot/data/game_data.json`. Attach existing behaviors from `GameDataLoader.PLANT_BEHAVIOR_SCHEMAS`, or add a new modular `Node` script under `scripts/behaviors/` and register it in `BehaviorFactory` + `GameDataLoader`.
2. **New Zombie**: Add an entry to `zombies` in `data/game_data.json` using existing abilities (`eat_plant`, `armor_absorb`, `vault_first_plant`, `shoot_projectile`, `enrage_on_armor_break`) or add a new behavior node.
3. **New Level**: Add a `LevelData` entry to `levels` in `data/game_data.json`; `LevelSelectController` and `WaveManager` discover it automatically from `FusionRegistry`.
4. **Custom Art / `Skeleton2D` Upgrade**: Replace procedural polygon geometry inside `PlantRig` (`scripts/visuals/plant_rig.gd`) and `ZombieRig` (`scripts/visuals/zombie_rig.gd`) or set `scene_rig_path` / `icon_path` on `PlantData`/`ZombieData` while keeping the public animation API intact.

---

## 3. Verification & Build Commands

```powershell
# Full headless verification (import + 10 test suites + main.tscn smoke):
powershell.exe -NoProfile -File tools/verify_pvz_fusion.ps1

# Full verification + standalone Windows EXE export & smoke test:
powershell.exe -NoProfile -File tools/verify_pvz_fusion.ps1 -BuildWindows
```

---

## 4. Next Steps for macOS / iOS Device Deployment (Optional)

- Open `pvz_fusion_godot/` in Godot 4.3-stable on macOS with iOS export templates installed.
- Set `application/app_store_team_id` in `pvz_fusion_godot/export_presets.cfg` (iOS preset), export `ios_demo/PvZ_Fusion_iOS.xcodeproj`, sign in Xcode, and run on physical iPhone hardware to validate SafeArea insets, touch ergonomics, and locked 60 FPS pacing.
- Optional minor polish items noted by the final Codex review: mid-vault dynamic planting clamp if a player places a plant behind a Polevaulter during its 1.75s leap, and adding custom hand-drawn `Skeleton2D` sprites/music tracks.
