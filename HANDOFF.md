# Agent Handoff — PvZ Fusion Remake (Godot 4 iOS + Windows Playable Demo)

> **STRICT SCOPE RULE**: Build the **Plants vs. Zombies Fusion** vertical slice styled like **PvZ2** strictly from our data-driven Phase 1 architecture (`FusionRegistry`, `EventBus`, `res://data/game_data.json`, modular `scripts/behaviors/`, decoupled `Node2D` Lawn vs. `CanvasLayer`/`Control` HUD & Fusion Almanac). **Do NOT rebrand, pivot to an unrelated mini-game, or hardcode plant/fusion/zombie/wave stats in scene scripts.** (An earlier off-plan "Moonfen" prototype was removed; only its 4 generic verified engine primitives and Godot 4.3 export pipeline were kept.)

---

## 1. Current Verified State (~50% Complete)

| Area | Status | Verified Files |
|---|---|---|
| **Phase 0: Reverse Engineering (`PC_PVZ-Fusion-4.2`)** | **100% DONE** | `docs/evidence/code_analysis.md`, `docs/evidence/asset_analysis.md`, `docs/evidence/raw_code/`, `docs/evidence/raw_assets/` |
| **Phase 1: Schemas, `EventBus`, `FusionRegistry`, `GameDataLoader`** | **100% DONE & HARDENED** | `docs/phase1_architecture.md`, `pvz_fusion_godot/project.godot`, `scripts/resources/*`, `scripts/autoload/*`, `scripts/data/*`, `tests/validate_game_data.gd` |
| **Phase 2 Engine Primitives (Reusable)** | **DONE (~45% of Phase 2)** | `scripts/gameplay/{lawn_grid,lane_simulator,touch_input_controller,wave_manager}.gd` + 5 passing headless suites (`validate_lawn_grid`, `validate_lane_simulator`, `validate_touch_input`, `validate_wave_manager`, `validate_gameplay_integration`) |
| **Godot 4.3 Toolchain & Export Pipeline** | **100% READY** | `tools/verify_pvz_fusion.ps1`, `pvz_fusion_godot/export_presets.cfg`, local `tools/godot/` (Godot 4.3-stable + Windows/iOS export templates, gitignored) |
| **Phase 2 Remaining (PvZ Fusion Gameplay)** | **NEXT** | `scripts/behaviors/*`, `LaneSimulator` extensions, `lawn_controller.gd`, `scenes/world/lawn.tscn`, sun orbs, lawnmowers, fusion execution |
| **Phase 3 (PvZ2 Visuals, Shaders, VFX, HUD & Almanac)** | **NEXT** | `assets/shaders/*`, `scripts/visuals/*`, `scripts/vfx/*`, `scenes/vfx/*.tscn`, `scripts/ui/*`, `scenes/ui/*.tscn` |
| **Phase 4 (Levels 3–5, `main.tscn` & Windows Demo)** | **PARTIAL (`Levels 1–2` done)** | Expand `data/game_data.json` to Levels 1–5, wire `scenes/world/main.tscn`, `Play_PvZ_Fusion_Demo.bat`, export `windows_demo/PvZ_Fusion_Demo.exe` |

### Reusable Engine Primitives Already Passing Under Godot 4.3
1. **`LawnGrid`** (`scripts/gameplay/lawn_grid.gd`, 501 checks): Generic `(col, row)` geometry & occupant grid. Configure to `5 rows × 9 cols` (`GRID_ORIGIN = Vector2(360, 175)`, `CELL_SIZE = Vector2(142, 175)`).
2. **`LaneSimulator`** (`scripts/gameplay/lane_simulator.gd`): 60 Hz deterministic swept-collision combat (`ALLY`/`HOSTILE`), armor overflow, bidirectional & diagonal projectiles, moving-target impact ordering, piercing (`max_hits = -1`), circular splash, deferred cleanup.
   - *Extensions needed for PvZ Fusion*: `second_armor` (shield), single-hit `explode_on_hit` (no direct+splash double-count on `super_cherry_bomb`), `on_before_damage` interception (`cherry_heal`), discrete bite timers (`[0.3333s, 1.10s]` per `1.35s`) instead of continuous contact DPS, and range/direction-aware `has_target`.
3. **`TouchInputController`** (`scripts/gameplay/touch_input_controller.gd`): Single-pointer touch/mouse capture with `DEVICE_ID_EMULATION` dedup, focus-loss cancellation, and `safe_layout()` using inverse `get_screen_transform()`.
   - *Extensions needed*: Wire HUD `EventBus.seed_drag_*` handoff + swipe-to-collect sun orbs + `-72px` upward touch drag preview lift.
4. **`WaveManager`** (`scripts/gameplay/wave_manager.gd`, 123 checks): Consumes our exact `LevelData`/`WaveData`/`SpawnEntry` schemas (`first_wave_delay`, `flag_wave_delay`, balanced lane selection, `advance_wave()`).
   - *Integration needed*: Host drives `advance_wave()` using PvZ Fusion's dynamic weighted HP rule (`body + armor1 + 0.2 * armor2 <= initial * Random(0.40, 0.65)` after `4.2s` → `1.8s` clamp; W9/W19 `0.0` → `min(30s, 100% kill)`) and emits `huge_wave_approaching` / `final_wave_approaching`.

---

## 2. Verification Commands (Godot 4.3-stable)

Portable Godot 4.3-stable (`Godot_v4.3-stable_win64.exe` + `_console.exe`) and official export templates (`tools/godot/templates/`) are already installed locally on Windows (gitignored; download from `https://github.com/godotengine/godot/releases/tag/4.3-stable` on a fresh machine).

```powershell
# Isolated import + all validation suites (zero errors/warnings enforced)
powershell.exe -NoProfile -File tools/verify_pvz_fusion.ps1

# Once scenes/world/main.tscn exists, also export & smoke-test standalone Windows .exe:
powershell.exe -NoProfile -File tools/verify_pvz_fusion.ps1 -BuildWindows
```

---

## 3. Non-Negotiable Technical Constraints

1. **Strict Static Typing (`warning=2` errors in `project.godot`)**: Explicit types on every var, param, return, loop var, array (`Array[T]`), and signal. Godot 4.3 compatibility: **no** 4.4-only `Dictionary[K, V]`, use `const X: PackedStringArray = ["a"]` literal syntax, use `floorf`/`ceilf`/`clampf`/`minf`/`maxf`, and do **not** add `class_name` to Autoloads (`event_bus.gd`, `fusion_registry.gd`).
2. **100% Data-Driven**: Read all plant stats, fusion recipes, projectiles, zombies, and Levels 1–5 exclusively from `FusionRegistry` (`res://data/game_data.json`). Catalog resources are immutable.
3. **Decoupled World vs. UI**: `Node2D` Lawn world (`scenes/world/lawn.tscn`) communicates with `CanvasLayer`/`Control` HUD & Fusion Almanac (`scenes/ui/*.tscn`) ONLY via `EventBus` signals + read-only `FusionRegistry` lookups. Never draw HUD/Almanac inside `Node2D._draw()`.
4. **Authentic PvZ Fusion 4.2 Balance (User-Approved)**:
   - Day Adventure Levels 1–5: `starting_sun = 500`, sky sun `25` every `7.5s`, `first_wave_delay = 15s`, `wave_max_interval = 30s`, `wave_min_interval = 4.2s`, `wave_early_advance_delay = 1.8s`, `hp_ratio ∈ [0.40, 0.65]`, W9/W19 `hp_advance_threshold = 0.0`, `flag_wave_delay = 5.0s`, difficulty 2 (`mult = 5`) budgets `max(1, floor(w * 5 / 3))`, doubled + guaranteed `FlagZombie` on W10/W20 (cap `50`/wave).
   - Lv 1 (10w): Normal, Flag *(in JSON)*; Lv 2 (10w): +Conehead *(in JSON)*; Lv 3 (10w): +Buckethead; Lv 4 (20w, 2 flags): Normal, Conehead, Polevaulter, Flag; Lv 5 (20w, 2 flags): Normal, Conehead, Buckethead, Hybrid Peashooter Zombie (+ optional verified `wall_nut_zombie` / `cherry_nut_zombie`), Flag.
   - Fusion rules: symmetric Base-5 recipes + `SuperCherryShooter`, `FULL_HEAL` inheritance, directional `on_fuse_event` (`cherry_explode_1800` only when `cherry_bomb` is placed catalyst, skipped for `sun_bomb`; `preserve_arm_timer` only when both base & result have `armed_landmine`, clamped `>= 0.5s`).
   - Death guard: `"killed"` / `"detonated"` fire death behaviors (`explode_on_death`, `sun_on_death`, `radial_burst_on_death`); `"fused"` / `"shoveled"` NEVER trigger death effects.
5. **Grid Coordinates (`1920×1080` `canvas_items` + `expand`)**: `GRID_ORIGIN = Vector2(360.0, 175.0)`, `CELL_SIZE = Vector2(142.0, 175.0)` (`5×9`, `W:H = 0.8114 ≈ 0.8084`), `MOWER_X_CELL = -0.65`, `BREACH_X_CELL = -1.15`, `ZOMBIE_SPAWN_X_CELL = 9.4`.
6. **iOS SafeArea & Touch Ergonomics**: Convert `DisplayServer.get_display_safe_area()` via unpadded `ViewportBounds.get_screen_transform().affine_inverse()` (no double `screen_get_scale()`). Passive containers use `MOUSE_FILTER_IGNORE`. Seed packets `>= 122×132` px with continuous `_gui_input()` drag forwarding (`EventBus.seed_drag_started/moved/ended` after `10 px` slop) + tap-to-plant + tap/swipe sun collection (`>= 72px` radius).

---

## 4. Prioritized Execution Plan to 100% Completion

1. **Expand `res://data/game_data.json` to Adventure Levels 1–5**: Add Levels 3, 4 (20 waves, 2 flags), and 5 (20 waves, 2 flags) plus optional verified `wall_nut_zombie` & `cherry_nut_zombie`.
2. **Extend `LaneSimulator` & Build Modular `scripts/behaviors/`**: Add `second_armor`, single-hit `explode_on_hit`, `on_before_damage` / `cherry_heal`, discrete bite timing, and `EntityBehavior` + `BehaviorFactory` covering all 16 plants/fusions (`shoot_projectile`, `produce_sun`, `defensive_wall`, `armed_landmine`, `instant_explode`, `explode_on_death`, `sun_on_damage/spawn/death/explode`, `cherry_heal`, `spawn_potato_on_damage`, `spawn_mines_on_explode`, `radial_burst_on_death`, `dynamic_attack_rate`) and zombie abilities (`eat_plant`, `armor_absorb`, `vault_first_plant`, `shoot_projectile`, `enrage_on_armor_break`).
3. **Build `LawnController` & `scenes/world/lawn.tscn`**: Integrate `LawnGrid (5×9)`, `LaneSimulator`, `WaveManager` (with dynamic weighted-HP early advancement), `FusionRegistry` (placement, fusion, `FULL_HEAL`, `on_fuse_event`, Almanac discovery), collectible sky/plant sun orbs (tap + swipe), 5 lane lawnmowers, and `TouchInputController` + `EventBus`.
4. **Build PvZ2 Visuals, Shaders, VFX & Procedural Audio**:
   - `assets/shaders/hit_flash.gdshader` (`_Brightness = clamp(15.0 * t + 1.0, 1.0, 4.0)` over `0.2s`, per-entity `ShaderMaterial`) & `fusion_aura.gdshader`.
   - `scripts/visuals/`: layered cutout `Node2D` `PlantRig` & `ZombieRig` (`AnimationPlayer`/`Tween`, ready to swap in `Skeleton2D` + `Polygon2D`, crack & `<2/3`/`<1/3` limb-drop stages), `ProjectileVisual`, `SunOrbVisual`, `LawnMowerVisual`, `LawnVisuals` (5×9 sunlit widescreen yard + Green / Gold+Ghost / Red / Shovel tile highlights), `ProceduralIconFactory`, and `SfxSynthesizer` (16-bit PCM WAV on `EventBus.sfx_requested`, silent in `--headless`).
   - `scripts/vfx/vfx_manager.gd` + all 10 `GPUParticles2D` `scenes/vfx/*.tscn` scenes referenced by `game_data.json` (clearing all 18 missing-asset warnings).
5. **Build Decoupled PvZ2 `CanvasLayer` HUD, SafeArea, Level Select & Fusion Almanac**:
   - `scenes/ui/hud.tscn` + `seed_packet.tscn`: top-left sun counter + seed packets with cooldown overlays & tap/drag handoff, top-right Shovel / **2x Fast-Forward** (`Engine.time_scale = 2.0`, resets to `1.0` on pause/menu/end) / Almanac (discovery badge) / Levels-Pause, bottom-right Wave Progress Bar with Flag markers, Huge/Final Wave & Victory/Defeat overlays.
   - `scenes/ui/fusion_almanac.tscn` (`PROCESS_MODE_ALWAYS`, SafeArea padded, Fusions / Plants / Zombies tabs reading `FusionRegistry`, persisted to `user://almanac_save.json`).
   - `scenes/ui/level_select_overlay.tscn` (Levels 1–5 picker).
6. **Wire `scenes/world/main.tscn`, Integration Tests, Windows Demo & Push**:
   - Set `run/main_scene="res://scenes/world/main.tscn"` in `project.godot`, create `Play_PvZ_Fusion_Demo.bat`, add full PvZ Fusion runtime smoke tests, run `powershell.exe -NoProfile -File tools/verify_pvz_fusion.ps1 -BuildWindows` (0 errors, 0 warnings), verify live GPU launch of `windows_demo/PvZ_Fusion_Demo.exe`, and push to GitHub.
