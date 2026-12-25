# Agent Handoff — PvZ Fusion Remake (Godot 4 iOS + Windows Playable Demo)

> **Purpose**: Complete technical handoff so another agent or developer can immediately pick up **Phases 2–4 and the Windows playable demo** with zero rework or context loss.

---

## 1. Current State Snapshot

| Phase | Status | Key Artifacts |
|---|---|---|
| **Phase 0: Reverse Engineering (`PC_PVZ-Fusion-4.2`)** | **DONE & VERIFIED** | `docs/evidence/code_analysis.md`, `docs/evidence/asset_analysis.md`, `docs/evidence/raw_code/`, `docs/evidence/raw_assets/` |
| **Phase 1: Godot 4 Architecture, Schemas & Loader** | **DONE, USER-APPROVED & VERIFIED IN GODOT 4.3** | `docs/phase1_architecture.md`, `pvz_fusion_godot/project.godot`, `scripts/resources/*`, `scripts/autoload/*`, `scripts/data/*`, `data/game_data.json`, `tests/validate_game_data.gd` |
| **Phase 2: Core Grid, Sun Economy, Fusion Engine & Behaviors** | **NOT STARTED (NEXT)** | Target: `scripts/behaviors/*`, `scripts/gameplay/*`, `scenes/world/lawn.tscn` |
| **Phase 3: PvZ2 Visuals, Rigs, Shaders, VFX, Audio, HUD & Almanac** | **NOT STARTED (NEXT)** | Target: `assets/shaders/*`, `scripts/visuals/*`, `scripts/vfx/*`, `scenes/vfx/*`, `scripts/ui/*`, `scenes/ui/*` |
| **Phase 4: Adventure Levels 1–5 & Windows Playable Demo** | **PARTIAL (`Levels 1-2` in JSON; `Levels 3-5`, `main.tscn`, & `.bat` NEXT)** | Target: expand `data/game_data.json` to Levels 1–5, wire `scenes/world/main.tscn`, `project.godot`, `Play_PvZ_Fusion_Demo.bat` |

### What Was Already Completed Right Before Handoff
1. **User explicitly approved Phase 1** with **authentic PvZ Fusion 4.2 balance** (`500` starting sun on Day Adventure Levels 1–5, exact Phase 0 wave budgets/timers) AND requested a **playable Windows demo running directly from the same Godot 4 project** (via portable Godot 4.3 + optional standalone export).
2. **`EventBus` (`pvz_fusion_godot/scripts/autoload/event_bus.gd`) already has the 5 Phase 2 signals added**:
   - `seed_cooldown_updated(plant_id: String, remaining_sec: float, total_sec: float)`
   - `level_start_requested(level_number: int)`
   - `level_retry_requested()`
   - `level_select_requested()`
   - `sfx_requested(sfx_name: String)`
3. **Real Godot 4.3-stable verification passed**:
   - Portable `Godot_v4.3-stable_win64.exe` & `Godot_v4.3-stable_win64_console.exe` (`4.3.stable.official.77dcf97d8`) were tested against `pvz_fusion_godot/`.
   - `--headless --path pvz_fusion_godot --import --quit` → **EXIT 0, 0 errors**.
   - `--headless --path pvz_fusion_godot --script res://tests/validate_game_data.gd` → **EXIT 0, ALL PASS** (only non-blocking warnings for the Phase 2+ VFX `.tscn` paths that don't exist yet).
   - *(Note: `tools/godot/` and `PC_PVZ-Fusion-4.2/` are gitignored because `Godot_v4.3-stable_win64.exe` is 126.76 MB and `PC_PVZ-Fusion-4.2/PlantsVsZombiesRH_Data/data.unity3d` is 456 MB.)*

---

## 2. Environment Setup for Incoming Agent

1. **Install Portable Godot 4.3-stable** (outside `pvz_fusion_godot/` so `res://` stays clean for iOS Xcode export):
   - Download URL: `https://github.com/godotengine/godot/releases/download/4.3-stable/Godot_v4.3-stable_win64.exe.zip` (or Linux/macOS equivalent for your machine; on the user's Windows PC, `tools/godot/` is already present locally).
   - Extract to `tools/godot/`.
2. **Baseline Verification Commands (Windows PowerShell)**:
   ```powershell
   .\tools\godot\Godot_v4.3-stable_win64_console.exe --headless --path pvz_fusion_godot --import --quit
   .\tools\godot\Godot_v4.3-stable_win64_console.exe --headless --path pvz_fusion_godot --script res://tests/validate_game_data.gd
   ```

---

## 3. Non-Negotiable Technical Constraints & Gotchas

1. **Strict Static Typing Enforced as Errors (`warning=2` in `project.godot`)**:
   - Every variable, parameter, return type, loop variable (`for i: int in range(...)`), array (`Array[T]`), and signal MUST be explicitly typed.
   - **Godot 4.3 Compatibility Rules**:
     - Do **NOT** use Godot 4.4-only typed dictionaries (`Dictionary[K, V]`). Use plain `Dictionary` with typed accessor methods.
     - For `const PackedStringArray`, use array literal syntax: `const FOO: PackedStringArray = ["a", "b"]` — do **NOT** write `PackedStringArray(["a", "b"])` in a `const` declaration (Godot 4.3 rejects constructor calls in `const`).
     - Use `floorf()`, `ceilf()`, `absf()`, `clampf()`, `minf()`, `maxf()` on `float`s.
     - Do **NOT** add `class_name` to `event_bus.gd` or `fusion_registry.gd` (avoids Autoload shadowing).
2. **Data-Driven Rule**:
   - NEVER hardcode plant stats, fusion pairs, zombie stats, or wave schedules inside gameplay/UI scripts. Read EVERYTHING from `FusionRegistry` (`PlantData`, `FusionRecipe`, `ProjectileData`, `ZombieData`, `LevelData`).
   - Treat all `GameCatalog` resources as **strictly immutable** (runtime state lives in entities/controllers; Almanac discovery lives in `FusionRegistry`).
3. **Architecture & Performance Guardrails** (full detail in `docs/phase1_architecture.md`):
   - Keep `Node2D` world/lawn cleanly decoupled from `CanvasLayer`/`Control` HUD & Fusion Almanac via `EventBus` signals + read-only `FusionRegistry` queries.
   - Use centralized 60 Hz 1D lane-indexed collision (`LaneSimulator`, lanes `0..4`) instead of scattered `Area2D` physics bodies so heavy PvZ Fusion waves stay locked at 60 FPS on iPhone.
   - Never route inner-loop combat hit checks through global `EventBus` signals (only presentation/HUD/audio/lifecycle events).
   - `LaneSimulator` fixed-tick timers are the sole authority for attack/bite/fuse timing (driving `AnimationPlayer`/rigs one-way).
   - Death reason guard: `"killed"` / `"detonated"` trigger death behaviors (`explode_on_death`, `sun_on_death`, `radial_burst_on_death`), while `"fused"` and `"shoveled"` NEVER trigger death blasts/drops.
   - `iOS SafeArea`: Convert `DisplayServer.get_display_safe_area()` via unpadded `ViewportBounds.get_screen_transform().affine_inverse()` (do NOT multiply by `screen_get_scale()`). Passive full-screen containers MUST use `MOUSE_FILTER_IGNORE`.
   - Seed packet drag handoff: When `_gui_input()` drag passes 10 px slop, suppress click and continuously forward `EventBus.seed_drag_started/moved/ended` (because Godot keeps GUI touch capture on the card instead of delivering to `_unhandled_input()`).
   - Hit-flash isolation: Share one `hit_flash.gdshader`, with **per-entity `ShaderMaterial` instances** (or Godot 4 `instance uniform`) so hitting one unit doesn't flash all units.

---

## 4. Key Phase 0 Verified Facts (Quick Reference)

Full citations & raw dumps live in `docs/evidence/code_analysis.md` and `docs/evidence/asset_analysis.md`:
- **Grid & Proportions**: 5×9 grid, PvZ Fusion cell ratio `1.35 / 1.67 = 0.8084`, `1920×1080` `canvas_items` + `expand`.
- **Hit-Flash Shader**: Uniform `_Brightness = clamp(15.0 * t + 1.0, 1.0, 4.0)` decaying over **`0.2s`** (`4.0 → 1.0`).
- **Animations (60 fps)**: Peashooter/Sun-Pea/Cherry-Pea/Pea-Mine shoot = `0.50s` (`AnimShoot` @ `0.3333s`); Pea-Nut shoot = `1.0s` (`AnimShoot` @ `0.75s`); CherryBomb/SunBomb fuse = `1.0s`; PotatoMine rise = `0.8333s`.
- **Fusion Rules**:
  - All 10 Base-5 cross-fusions + Tier-2 `SuperCherryShooter` are **symmetric** (`FULL_HEAL` to 100% `result_max_hp`).
  - `on_fuse_event = "cherry_explode_1800"`: fires immediate `1800` dmg 3×3 explosion **only when `cherry_bomb` is the placed catalyst** (explicitly skipped for `sun_bomb`).
  - `on_fuse_event = "preserve_arm_timer"`: carries over remaining `armed_landmine` timer (clamped `>= 0.5s`) **only when both existing base & result have `armed_landmine`** (e.g. `potato_mine + sunflower → sun_mine`).
- **Adventure Levels 1–5 Exact Pools & Wave Budgets** (Day starting sun = `500`, sky sun `25` / `7.5s`, `first_wave_delay = 15s`, `wave_max_interval = 30s`, `wave_min_interval = 4.2s`, `wave_early_advance_delay = 1.8s`, `hp_ratio ∈ [0.40, 0.65]`, pre-huge W9/W19 `hp_advance_threshold = 0.0`, `flag_wave_delay = 5.0s`, difficulty 2 `mult = 5`, budget `max(1, floor(wave * 5 / 3))`, doubled + guaranteed `FlagZombie` on `wave % 10 == 0`, cap `50`/wave):
  - **Lv 1** (10 waves, 1 Flag): `normal_zombie`, `flag_zombie` *(already in `game_data.json`)*
  - **Lv 2** (10 waves, 1 Flag): `+ cone_zombie` *(already in `game_data.json`)*
  - **Lv 3** (10 waves, 1 Flag): `+ bucket_zombie`
  - **Lv 4** (20 waves, 2 Flags @ W10 & W20): `normal_zombie`, `cone_zombie`, `polevaulter_zombie`, `flag_zombie`
  - **Lv 5** (20 waves, 2 Flags @ W10 & W20): `normal_zombie`, `cone_zombie`, `bucket_zombie`, `peashooter_zombie` (hybrid!), plus optional verified armored hybrids `wall_nut_zombie` (`270 + 1100` armor1, `0.1527 cells/s`) and `cherry_nut_zombie` (`270 + 1100` armor1, `0.1527 cells/s`, 50% cherry dmg), `flag_zombie`
- **Zombie Bite Timing**: `50` dmg on `PlayEatSound` events at `[0.3333s, 1.10s]` per `1.35s` cycle (`74.07` avg DPS at `1.0×` speed). Arm drop `<2/3` body HP, head drop `<1/3` body HP.

---

## 5. Locked Shared Contracts for Phases 2–4

Use these exact coordinates and interfaces so gameplay, visuals, UI, and main composition snap together cleanly:

### 5.1 Shared Grid Geometry (`1920×1080` layout reference)
- `GRID_ORIGIN = Vector2(360.0, 175.0)`
- `CELL_SIZE = Vector2(142.0, 175.0)` (`142 / 175 = 0.8114 ≈ 0.8084`; 5×9 board spans `X: 360..1638`, `Y: 175..1050`)
- `MOWER_X_CELL = -0.65` (`X ≈ 268`), `BREACH_X_CELL = -1.15`, `ZOMBIE_SPAWN_X_CELL = 9.4` (`X ≈ 1695`)

### 5.2 Remaining Implementation Plan (Workstreams)

#### A. Phase 4 Data Expansion & Top-Level Wiring
- **`pvz_fusion_godot/data/game_data.json`**:
  - Add Levels 3, 4 (20 waves, 2 flags), and 5 (20 waves, 2 flags) using the exact Phase 0 wave budgets and zombie pools above.
  - Optionally add verified `wall_nut_zombie` and `cherry_nut_zombie` (if adding `cherry_damage_mult` to `armor_absorb`, register it in `GameDataLoader.ZOMBIE_ABILITY_SCHEMAS["armor_absorb"]`).
- **`pvz_fusion_godot/scenes/world/main.tscn` & `scripts/gameplay/main_controller.gd`**:
  - Compose `Lawn` (`res://scenes/world/lawn.tscn`), `HudLayer/HUD` (`res://scenes/ui/hud.tscn`), `OverlayLayer/FusionAlmanac` (`res://scenes/ui/fusion_almanac.tscn`), `OverlayLayer/LevelSelect` (`res://scenes/ui/level_select_overlay.tscn`), and `SfxSynthesizer`.
  - Load/save `user://almanac_save.json` via `FusionRegistry.deserialize_almanac_state()` / `serialize_almanac_state()`.
  - Boot directly into playable Level 1 (with `Levels (1-5)` button in top-right HUD so Windows demo testers can jump straight into any level).
  - Properly pause tree & reset `Engine.time_scale = 1.0` when opening Almanac, Pause/Level Select, or on level end.
- **`pvz_fusion_godot/project.godot`**:
  - Set `run/main_scene="res://scenes/world/main.tscn"`.
  - Add desktop window overrides: `window/size/window_width_override=1280`, `window/size/window_height_override=720`, `window/size/resizable=true` (keeps `1920×1080` `canvas_items` + `expand` intact for iOS while opening cleanly on Windows monitors).
- **Windows Playable Demo Launcher**:
  - Create `Play_PvZ_Fusion_Demo.bat` at repo root launching `tools\godot\Godot_v4.3-stable_win64.exe --path pvz_fusion_godot` (and optionally export a standalone `windows_demo\PvZ_Fusion_Demo.exe` if Godot 4.3 Windows export templates are available).

#### B. Phase 2 Core Gameplay, Modular Behaviors & Touch/Mouse Input
- **`pvz_fusion_godot/scripts/behaviors/`**:
  - `entity_behavior.gd` (`DamageContext`, `setup`, `tick`, `on_before_damage`, `on_damaged`, `on_death(reason)`, `on_explosion_resolved`) + `behavior_factory.gd` (dynamically instantiates modular `Node` scripts from `PlantData.behaviors` / `ZombieData.abilities`).
  - Implement all behaviors in `game_data.json`: `shoot_projectile`, `produce_sun`, `defensive_wall`, `armed_landmine`, `instant_explode`, `explode_on_death`, `sun_on_damage`, `sun_on_spawn`, `sun_on_death`, `sun_on_explode`, `cherry_heal`, `spawn_potato_on_damage`, `spawn_mines_on_explode`, `radial_burst_on_death` (36-pea burst), `dynamic_attack_rate`, plus zombie abilities `eat_plant` (authoritative `[0.3333, 1.1]` / `1.35s`), `armor_absorb`, `vault_first_plant`, `shoot_projectile` (leftward `zombie_pea`), `enrage_on_armor_break`.
- **`pvz_fusion_godot/scripts/gameplay/` & `scenes/world/lawn.tscn`**:
  - `lawn_grid.gd`: 5×9 coordinate mapping, cell occupancy, valid/fusion/invalid placement queries.
  - `lane_simulator.gd`: 60 Hz deterministic per-lane 1D combat engine (multi-faction rightward/leftward/angled projectiles, swept collision, single-hit `explode_on_hit` for `super_cherry_bomb`, circular vs 3×3 Chebyshev AoE, per-plant `small_sun_pea` 3-hit sun counter, `FusionRegistry.find_fusion` + `compute_inherited_hp` + directional `on_fuse_event` + `mark_fusion_discovered`, sky/plant sun orbs with generous `>= 72px` collect radius, 5 lane lawnmowers).
  - `wave_manager.gd`: Levels 1–5 timeline execution, dynamic weighted HP early advance, W9/W19 `min(30s, 100% kill)`, final wave kill-all victory condition, `GetRowWithMinSpawns` lane balancing.
  - `touch_input_controller.gd`: Tap-to-plant, continuous drag-and-drop via `EventBus.seed_drag_*` (`-72px` touch lift, Green / Gold+Ghost / Red tile highlights), shovel removal, tap + swipe-to-collect sun orbs.
  - `lawn_controller.gd` (root of `scenes/world/lawn.tscn`): Exposes `start_level(level_number: int)`, `stop_level()`, `get_sun() -> int`, `get_current_level_number() -> int`.

#### C. Phase 3 PvZ2 Visuals, Rigs, Shaders, VFX & Procedural Audio
- **`pvz_fusion_godot/assets/shaders/`**:
  - `hit_flash.gdshader` (`_Brightness` `1.0..4.0` decaying over `0.2s` per entity).
  - `fusion_aura.gdshader` (golden pulsing highlight for fusion targets & ghosts).
- **`pvz_fusion_godot/scripts/visuals/`**:
  - `plant_rig.gd` (`PlantRig` layered cutout `Node2D` rig ready for future `Skeleton2D` + `Polygon2D`, distinct art for all 16 plants + squash/stretch plant pop, shoot recoil, hit-flash, fusion birth, damage crack stages, armed mine pop-up, fuse swell, ghost mode).
  - `zombie_rig.gd` (`ZombieRig` layered cutout rig with Cone, Bucket, Flag, Polevaulter pole, Peashooter-head hybrid, walk/eat/bite/vault/shoot, armor drop, `<2/3` arm drop, `<1/3` head drop, ash/collapse death).
  - `projectile_visual.gd`, `sun_orb_visual.gd`, `lawn_mower_visual.gd`.
  - `lawn_visuals.gd` (PvZ2 backlit widescreen yard with overscan past `1920×1080`, alternating grass tiles, porch, street, Green / Gold+Ghost / Red / Shovel tile highlights).
  - `procedural_icon_factory.gd` (cached `ImageTexture` icons for all plants & zombies used by Seed Packets and Fusion Almanac).
  - `sfx_synthesizer.gd` (in-memory 16-bit PCM `AudioStreamWAV` SFX on `EventBus.sfx_requested`; no-ops cleanly in `--headless`).
- **`pvz_fusion_godot/scripts/vfx/` & `scenes/vfx/`**:
  - `vfx_manager.gd` + `GPUParticles2D` one-shot scenes for ALL 9 VFX paths referenced in `game_data.json` (`fusion_burst_vfx.tscn`, `fusion_cherry_vfx.tscn`, `fusion_sun_bomb_vfx.tscn`, `cherry_explosion_vfx.tscn`, `pea_splat_vfx.tscn`, `sun_splat_vfx.tscn`, `cherry_splat_vfx.tscn`, `nut_splat_vfx.tscn`, `potato_splat_vfx.tscn`) plus `sun_pop_vfx.tscn`.

#### D. Phase 3–4 PvZ2 HUD, SafeArea, Level Select & Fusion Almanac
- **`pvz_fusion_godot/scripts/ui/` & `scenes/ui/`**:
  - `safe_area_container.gd` (inverse `get_screen_transform()` on unpadded `ViewportBounds`, `MOUSE_FILTER_IGNORE` on passive containers).
  - `hud.tscn` + `hud_controller.gd` + `seed_packet.tscn` + `seed_packet.gd`: Top-left sun counter + `>= 122×132` px seed packets with cooldown curtains + dual tap/drag `_gui_input()`; top-right Shovel, **2x Fast-Forward** (`Engine.time_scale = 2.0`), **Almanac** (discovery badge), **Levels / Pause**; bottom-right Wave Progress Bar with Flag markers; Huge Wave / Final Wave / Victory / Defeat banners.
  - `fusion_almanac.tscn` + `fusion_almanac_controller.gd` (`PROCESS_MODE_ALWAYS`, SafeArea padded, Fusions / Plants / Zombies tabs reading `FusionRegistry`, recipe cards with discovered vs. silhouette+hint + demo spoiler toggle).
  - `level_select_overlay.tscn` + `level_select_controller.gd` (Levels 1–5 picker with zombie previews, wave counts, cleared badges).

---

## 6. Verification Checklist Before Calling Phases 2–4 Done

1. **Headless Import & Strict Typing**:
   `.\tools\godot\Godot_v4.3-stable_win64_console.exe --headless --path pvz_fusion_godot --import --quit` → **0 errors, 0 warnings**.
2. **Data & VFX Asset Parity**:
   `.\tools\godot\Godot_v4.3-stable_win64_console.exe --headless --path pvz_fusion_godot --script res://tests/validate_game_data.gd` → **0 errors, 0 warnings** (all 5 levels + all VFX `.tscn` paths resolved!).
3. **Automated Headless Runtime Smoke Test**:
   Instantiate `res://scenes/world/main.tscn` and simulate Levels 1–5 boot, tap/drag planting, core fusions (`Sun-Pea`, `Pea-Nut`, `Cherry-Pea` + `cherry_explode_1800`, `Cherry-Nut`, `Potato-Nut`, `Super Cherry Shooter`), projectile hits/pierce/splash, zombie bites & vaulting, lawnmower wipe, dynamic wave advancement, 2x speed, shovel, and Almanac open/close/save/load with **0 runtime errors**.
4. **Real Windows Windowed GPU Launch**:
   Run `Play_PvZ_Fusion_Demo.bat` (or `Godot_v4.3-stable_win64.exe --path pvz_fusion_godot --quit-after 180`) on Windows to verify shaders, `GPUParticles2D`, icons, and HUD render with **0 errors**.
5. **Code Review**: Run static/Codex audit across all new GDScript and `.tscn` files before final delivery.
