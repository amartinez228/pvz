# Project Handoff — PvZ Fusion Remake (Phases 0–4 Complete)

> **Status**: **Phases 0–4, the PvZ2 Painted HUD Chrome & PopAnim Animation Overhaul, the Expanded 25-Plant / 24-Recipe Fusion Tree (Tier 1–3 + Multi-Route Upgrades), iPhone (iOS) Deployment Hardening (Sprints 1–3), and the standalone Windows playable demo are COMPLETE and verified** (`tools/verify_pvz_fusion.ps1 -BuildWindows`: **14/14 PASS, 0 errors, 0 warnings, 0 leaks**, plus live Vulkan Mobile GPU verification across 16:9, zoomed keyframes, 19.5:9 iPhone, and 4:3 iPad aspects and read-only OpenAI Codex CLI diff reviews with all findings resolved). See `docs/ios_and_visual_audit_report.md` for the complete audit and resolution checklist.

---

## 1. Completed Deliverables

| Phase | Status | Key Files |
|---|---|---|
| **Phase 0: Reverse Engineering (`PC_PVZ-Fusion-4.2`)** | **100% DONE** | `docs/evidence/code_analysis.md`, `docs/evidence/asset_analysis.md`, `docs/evidence/raw_code/`, `docs/evidence/raw_assets/` |
| **Phase 1: Schemas, `EventBus`, `FusionRegistry`, Loader** | **100% DONE** | `docs/phase1_architecture.md`, `pvz_fusion_godot/project.godot`, `scripts/resources/*`, `scripts/autoload/*`, `scripts/data/*` |
| **Phase 2: 5×9 Grid, Simulator, Behaviors, Fusion Engine, Touch/Mouse** | **100% DONE** | `scripts/gameplay/{lawn_grid,lane_simulator,touch_input_controller,wave_manager,lawn_controller,main_controller,plant_entity,zombie_entity,projectile_entity,sun_orb,lawn_mower}.gd`, `scripts/behaviors/*` (24 modular scripts), `scenes/world/{lawn,main}.tscn` |
| **Phase 3: PvZ2 Visuals, Sculpted HUD Chrome, PopAnim Rigs, Shaders, VFX, SFX/BGM & Almanac** | **100% DONE** | `assets/art/{lawn,plants,zombies,projectiles,props,ui,vfx,parts}` (109 mipmapped PNGs incl. all 25 plants, 4 articulated expansion heads, damaged defensive states, painted PvZ2 Seed Packets, Sun Bank, 4-socket Plant Food capsule, mossy-stone Wave Bar, circular glossy HUD buttons/icons & muzzle/crumb VFX), `assets/shaders/{hit_flash,fusion_aura}.gdshader`, `scripts/visuals/*` (PopAnim `PlantRig` & `ZombieRig` with stem-to-head lag, blinking eyelids, 3-phase recoil + muzzle flashes, asymmetric shambling gait, chomp crunches, hat rattle, parabolic gravity-bounce debris & ash-burn eyes; comet-trail `ProjectileVisual`; `SfxSynthesizer` with mute + daytime BGM), `scripts/vfx/*` (cached/pooled `VfxManager` + `BurstVfx`), `scripts/ui/*` (emboldened `FontVariation`, sculpted HUD chrome, floating comic banners), `scenes/ui/*.tscn` |
| **Phase 4: Adventure Levels 1–5, Expanded Fusion Tree & Windows/iOS Packaging** | **100% DONE** | `data/game_data.json` (8 projectiles incl. piercing-splash `rolling_cherry_nut`, 25 plants incl. Repeater, Twin Sunflower, Giant Wall-nut, Gatling Pea, Double Cherry-Pea, Cherry Gatling, Super Sun-Nut, Twin Sun-Pea & Explosive Pea-Nut, 24 symmetric recipes across Tiers 1–3 with multi-order upgrade paths, 8 zombies incl. 3 hybrids, Levels 1–5), `assets/ios/` (all iPhone/iPad/App Store icons + launch screen), `export_presets.cfg`, `Play_PvZ_Fusion_Demo.bat`, `tools/verify_pvz_fusion.ps1`, local `windows_demo/PvZ_Fusion_Demo.exe` |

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

## 4. Next Steps for macOS / iOS Device Deployment

- Open `pvz_fusion_godot/` in Godot 4.3-stable (or Godot 4.4+ for native Apple Metal) on macOS with iOS export templates installed (`ios.zip`).
- Set your Apple Developer Team ID (`application/app_store_team_id`) in `pvz_fusion_godot/export_presets.cfg` (all required iPhone/iPad/App Store icon PNGs, `@2x`/`@3x` launch storyboard art, arm64 architecture, and landscape-only orientation settings are already wired).
- Export `ios_demo/PvZ_Fusion_iOS.xcodeproj`, sign in Xcode, and run on physical iPhone/iPad hardware.
