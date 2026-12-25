# PvZ Fusion Remake — Phase 1 Godot 4 Architecture Specification

> **Phase Gate Status**: **Phase 1 ONLY** (Project Configuration, Folder Structure, Typed Resource Schemas, `EventBus`, `GameDataLoader`, `FusionRegistry`, External JSON Data Contract, and Non-Gameplay Validation Harness).
> No Phase 2 gameplay scenes (`.tscn`) or runtime simulation/UI loop scripts have been created yet; Phase 2 begins only after user approval of this architecture.

---

## 1. Executive Summary & Platform Target

This remake of **Plants vs. Zombies Fusion (v4.2 reference)** is engineered in **Godot 4.3+ / 4.4** (strictly statically typed GDScript, cross-compatible across Godot 4.3 and 4.4) targeting **iOS Landscape at locked 60 FPS** using Godot's **Mobile** Vulkan/Metal renderer (`rendering_method = "mobile"`).

### Architectural Pillars
1. **Strict Data-Driven Extensibility**: Adding a new plant, fusion recipe, zombie, projectile, or level requires **only** entries in `res://data/game_data.json` plus self-contained modular behavior `Node` scripts (for new mechanics)—**zero edits** to the core lawn grid, lane simulator, or wave manager.
2. **Decoupled Simulation vs. UI**: Gameplay lives in a `Node2D` world tree while HUD and the in-game **Fusion Almanac** live in `CanvasLayer`/`Control` trees, communicating strictly via typed signals on `EventBus` and read-only catalog queries on `FusionRegistry`.
3. **Immutable Catalog + Transactional Reload**: `GameDataLoader` parses and validates `res://data/game_data.json` into immutable typed `Resource` objects wrapped in a single `GameCatalog` root resource (also supporting single-file `.tres` snapshotting). `FusionRegistry` swaps lookup tables atomically only if validation yields zero errors.
4. **Centralized 1D Lane-Indexed Simulation**: Combat collision uses deterministic per-lane 1D swept intervals (`lane_index` 0..4) instead of scattered `Area2D` physics bodies—preventing cross-lane leakage, eliminating physics broadphase overhead at high projectile counts, and keeping frame times stable at 60 FPS on iPhone.
5. **iOS-First Display & Touch Ergonomics**: `canvas_items` + `expand` stretch over a `1920x1080` layout reference, hardware SafeArea inset conversion via inverse `get_screen_transform()`, finger-indexed `_unhandled_input()` lawn gestures, and rig hooks designed for seamless Phase 3 upgrade from placeholder `Sprite2D` rigs to `Skeleton2D` + `Polygon2D` + `AnimationPlayer`.

### Key Architectural Review Notes (Codex CLI Pre-Implementation Consultation)
Before writing GDScript, this architecture was reviewed via read-only Codex CLI consultation (`-Mode consult -Reasoning high`). High-signal findings incorporated into Phase 1:
- **Exact Godot 4.3/4.4 `project.godot` types**: `window/handheld/orientation=4` (integer `DisplayServer.SCREEN_SENSOR_LANDSCAPE`, not a string), `window/ios/allow_high_refresh_rate=false` (prevents 120 Hz ProMotion variance), and all six strict GDScript compiler checks promoted to error level (`=2`).
- **Touch + Mouse Emulation**: Keep `pointing/emulate_mouse_from_touch=true` so Godot `Control`/`BaseButton` HUD controls receive touch clicks natively on iOS, while lawn gestures bind strictly to `InputEventScreenTouch`/`InputEventScreenDrag` in `_unhandled_input()` with per-finger `index` ownership.
- **No 4.4-Only Typed Dictionaries**: Avoid `Dictionary[K, V]` (Godot 4.4+) and typed `const Array[T]` literals; use plain `Dictionary` behind typed getters and `PackedStringArray` constants/signals for 100% Godot 4.3 and 4.4 compatibility.
- **Autoload Shadowing Prevention**: `event_bus.gd` and `fusion_registry.gd` intentionally omit `class_name` so they never collide with the `EventBus` and `FusionRegistry` Autoload singletons.
- **Immutable Catalog & `Resource.duplicate(true)` Trap**: Godot 4.3/4.4 `Resource.duplicate(true)` does **not** deep-copy sub-resources stored inside `Array[T]` (such as `LevelData.spawn_timeline`). All catalog resources are treated strictly as immutable read-only definitions; runtime match state and Almanac discovery progress live outside catalog resources.
- **SafeArea Retina Double-Scaling Trap**: Godot 4.3/4.4 iOS `DisplayServer.get_display_safe_area()` already scales UIKit insets into display pixel space—never multiply by `screen_get_scale()` again. Convert the safe rect via the unpadded HUD root's inverse `get_screen_transform()`.
- **Export Inclusion Rule**: When configuring iOS export presets in Phase 2+, explicitly add `data/*.json` to the non-resource export filter and register string-referenced `.tscn` VFX/rig scenes so Godot's export packager does not strip them.

---

## 2. Project Configuration (`pvz_fusion_godot/project.godot`)

| Setting | Value | Rationale |
|---|---|---|
| `config_version` | `5` | Godot 4.x standard project format |
| `application/config/features` | `PackedStringArray("4.3", "Mobile")` | Targets Godot 4.3+ & 4.4 with Mobile renderer profile |
| `application/run/max_fps` | `60` | Locks frame pacing to 60 FPS |
| `physics/common/physics_ticks_per_second` | `60` | Matches simulation tick cadence to 60 Hz display |
| `display/window/size/viewport_width` | `1920` | 16:9 landscape layout reference width |
| `display/window/size/viewport_height` | `1080` | 16:9 landscape layout reference height |
| `display/window/stretch/mode` | `"canvas_items"` | Crisp vector/UI/2D rendering at native Retina resolution |
| `display/window/stretch/aspect` | `"expand"` | Zero letterboxing on 19.5:9 iPhones & 4:3 iPads |
| `display/window/handheld/orientation` | `4` | `SCREEN_SENSOR_LANDSCAPE` (both landscape orientations) |
| `display/window/vsync/vsync_mode` | `1` | Enabled VSync for tear-free frame delivery |
| `display/window/ios/allow_high_refresh_rate` | `false` | Locks iPhone ProMotion screens to 60 Hz |
| `input_devices/pointing/emulate_mouse_from_touch` | `true` | Enables native Godot `Control`/`Button` interaction on iOS |
| `input_devices/pointing/emulate_touch_from_mouse` | `true` | Allows desktop mouse testing of iOS touch gesture paths |
| `rendering/renderer/rendering_method` | `"mobile"` | Godot Mobile renderer (Vulkan/MoltenVK in 4.3, native Metal in 4.4 on iOS) |
| `rendering/renderer/rendering_method.mobile` | `"mobile"` | Explicitly pins mobile export builds to Mobile renderer |
| `debug/gdscript/warnings/*` | `2` (Error) | Enforces `untyped_declaration`, `inferred_declaration`, `inference_on_variant`, `unsafe_method_access`, `unsafe_property_access`, `unsafe_call_argument` as compile-time errors |

### Registered Autoloads (Load Order)
1. `EventBus` → `*res://scripts/autoload/event_bus.gd`
2. `FusionRegistry` → `*res://scripts/autoload/fusion_registry.gd`

---

## 3. Repository & `res://` Folder Structure

```text
pvz_fusion_godot/
├── project.godot                            # Mobile renderer, iOS landscape, 60 FPS, strict typing, Autoloads
├── icon.svg                                 # Project icon placeholder
├── data/
│   └── game_data.json                       # Authoritative external data catalog (Phase 0 evidence-backed)
├── resources/
│   └── generated/                           # Optional exported single-file GameCatalog .tres snapshots
├── scripts/
│   ├── autoload/
│   │   ├── event_bus.gd                     # Autoload: EventBus (typed cross-system signals)
│   │   └── fusion_registry.gd               # Autoload: FusionRegistry (O(1) lookups, HP calc, Almanac state)
│   ├── resources/
│   │   ├── plant_data.gd                    # class_name PlantData
│   │   ├── projectile_data.gd               # class_name ProjectileData
│   │   ├── fusion_recipe.gd                 # class_name FusionRecipe (with HpInheritanceMode enum)
│   │   ├── zombie_data.gd                   # class_name ZombieData
│   │   ├── spawn_entry.gd                   # class_name SpawnEntry
│   │   ├── wave_data.gd                     # class_name WaveData
│   │   ├── level_data.gd                    # class_name LevelData
│   │   └── game_catalog.gd                  # class_name GameCatalog (root .tres container)
│   ├── data/
│   │   ├── data_validation_result.gd        # class_name DataValidationResult
│   │   └── game_data_loader.gd              # class_name GameDataLoader (JSON/.tres parser + schema validator)
│   ├── gameplay/                            # [Phase 2] LawnGrid, LaneSimulator, WaveManager, TouchInputController
│   ├── behaviors/                           # [Phase 2] Modular PlantBehavior / ProjectileBehavior / ZombieAbility Nodes
│   └── ui/                                  # [Phase 2] HUDController, SafeAreaMarginContainer, FusionAlmanacController
├── scenes/
│   ├── world/                               # [Phase 2] main.tscn, lawn.tscn
│   ├── entities/                            # [Phase 2] plant_entity.tscn, zombie_entity.tscn, projectile_entity.tscn, sun_orb.tscn
│   ├── vfx/                                 # [Phase 2] fusion_burst_vfx.tscn, cherry_explosion_vfx.tscn, hit_vfx.tscn
│   └── ui/                                  # [Phase 2] hud.tscn, seed_packet.tscn, fusion_almanac.tscn
├── assets/
│   ├── art/{plants,zombies,projectiles,lawn,ui}/
│   ├── audio/{sfx,bgm}/
│   └── shaders/                             # [Phase 2] hit_flash.gdshader (_Brightness), fusion_aura.gdshader
└── tests/
    └── validate_game_data.gd                # Headless SceneTree non-gameplay data/schema/round-trip validator
```

### Dependency Direction (Strictly Acyclic)
```mermaid
flowchart LR
    R["scripts/resources/* (Immutable Resources)"]
    V["DataValidationResult"]
    L["GameDataLoader"]
    EB["EventBus (Autoload)"]
    FR["FusionRegistry (Autoload)"]
    W["[Phase 2] Node2D World / Lawn"]
    UI["[Phase 2] CanvasLayer HUD & Almanac"]

    L --> R
    L --> V
    FR --> L
    FR --> R
    FR --> EB
    W --> FR
    W --> EB
    UI --> FR
    UI --> EB
```

---

## 4. Decoupled Scene Hierarchy & `EventBus` Contract

### Planned Phase 2 Runtime Scene Tree (Not Yet Created)
```text
Main (Node)
├── WorldRoot (Node2D)                         # Gameplay simulation & rendering
│   ├── Camera2D                               # Centered on lawn board rectangle
│   ├── LawnBackground (Node2D)                # Extended yard art covering 19.5:9 & 4:3 overscan
│   ├── LawnGrid (Node2D)                      # 5x9 logical grid coordinate mapping & cell occupancy
│   ├── LaneSimulator (Node)                   # Centralized 60 Hz 1D lane combat & swept hit resolution
│   ├── WaveManager (Node)                     # Reads LevelData.spawn_timeline & dynamic HP advancement
│   ├── TouchInputController (Node)            # _unhandled_input() finger-tracked lawn gestures
│   ├── EntitiesLayer (Node2D, y_sort_enabled=true)
│   │   ├── PlantsContainer (Node2D, y_sort_enabled=true)
│   │   ├── ZombiesContainer (Node2D, y_sort_enabled=true)
│   │   ├── ProjectilesContainer (Node2D, y_sort_enabled=true)
│   │   └── SunOrbsContainer (Node2D, y_sort_enabled=true)
│   └── VfxLayer (Node2D)                      # Fusion flash, explosions, floating sun/damage feedback
├── HudLayer (CanvasLayer, layer=10)           # Pure UI — never directly mutates LawnGrid
│   └── ViewportBounds (Control, full_rect, MOUSE_FILTER_IGNORE) # Unpadded full-viewport transform reference
│       └── SafeAreaRoot (Control, full_rect, MOUSE_FILTER_IGNORE) # Dynamically applies DisplayServer.get_display_safe_area()
│           ├── TopBar (HBoxContainer)         # Interactive seed packets / shovel / Almanac (MOUSE_FILTER_STOP on controls)
│           ├── WaveProgressBar (Control)      # Bottom-right progress + flag wave markers
│           └── BannerOverlay (Control, MOUSE_FILTER_IGNORE) # "A HUGE WAVE OF ZOMBIES IS APPROACHING"
└── OverlayLayer (CanvasLayer, layer=20)
    └── OverlayViewportBounds (Control, full_rect, MOUSE_FILTER_IGNORE)
        └── SafeAreaAlmanacRoot (Control, full_rect, MOUSE_FILTER_IGNORE) # Hardware SafeArea padding for Almanac
            └── FusionAlmanacScreen (Control)        # Tabbed Plants / Zombies / Fusions codex & recipe tree viewer
```

### `EventBus` Signal Categories (`res://scripts/autoload/event_bus.gd`)
All signals are strictly typed (using native `PackedStringArray` instead of typed `Array[String]` in signal signatures for Godot 4.3/4.4 compatibility):
- **Economy**: `sun_changed`, `sun_collected`, `sun_spent`
- **Planting / Shovel / Fusion**: `seed_selected`, `seed_selection_cleared`, `seed_drag_started`, `seed_drag_moved`, `seed_drag_ended`, `shovel_toggled`, `plant_placed`, `plant_removed`, `plant_fused`, `fusion_preview_updated`, `fusion_rejected`
- **Entity Lifecycle (HUD/Audio/VFX only)**: `plant_damaged`, `plant_died`, `zombie_spawned`, `zombie_damaged`, `zombie_died`, `lane_mower_triggered`
- **Match & Wave Flow**: `level_loaded`, `wave_started`, `huge_wave_approaching`, `final_wave_approaching`, `wave_progress_changed`, `level_completed`, `level_failed`, `pause_toggled`, `game_speed_changed`
- **Fusion Almanac**: `almanac_open_requested`, `almanac_closed`, `fusion_discovered`, `entity_discovered`
- **Catalog**: `catalog_reloaded`

> **Concurrency Guardrail**: High-frequency inner-loop hit checks and armor damage math run via direct method calls inside `LaneSimulator` (Phase 2), **never** via global synchronous `EventBus` signals, preventing reentrant array mutation during lane iteration.

---

## 5. Data-Driven `Resource` Schemas & Semantic Contracts

All schemas live in individual scripts under `res://scripts/resources/`, have parameterless `_init()`, export all persisted fields via `@export`, and serialize cleanly to/from both `game_data.json` and `GameCatalog` `.tres` snapshots.

### 5.1 `PlantData` (`plant_data.gd`)
| Field | Type | Semantics & Units |
|---|---|---|
| `id` | `String` | Unique snake_case ID; must not contain `\|` |
| `display_name` | `String` | Player-facing name |
| `sun_cost` | `int` | Sun cost (`>= 0`; `0` or combined recipe cost for fusion-only hybrids) |
| `cooldown` | `float` | Seed packet recharge time in seconds (`>= 0.0`) |
| `max_hp` | `float` | Base maximum HP (`>= 1.0`) |
| `attack_rate` | `float` | **Attack interval in seconds** (`0.0` = passive / non-attacking / instant plant) |
| `projectile_id` | `String` | References `ProjectileData.id` (`""` if plant does not fire projectiles) |
| `tier` | `int` | `0` = base plant, `1` = Tier-1 fusion hybrid, `2+` = advanced fusion |
| `behaviors` | `Array[String]` | Ordered modular behavior IDs validated against `PLANT_BEHAVIOR_SCHEMAS` |
| `damage` | `float` | Summary/default direct damage. For ranged plants (`projectile_id != ""`), `ProjectileData.damage` is authoritative; for multi-stage or explosive behaviors (`potato_nut` 500 stage blast / 1800 death blast), each behavior's own `explosion_damage` parameter is authoritative and `PlantData.damage` acts as Almanac summary/fallback. |
| `is_hybrid` | `bool` | `true` for fused hybrid species |
| `description` | `String` | Fusion Almanac text |
| `scene_rig_path` | `String` | Optional `@export_file("*.tscn")` visual rig path |
| `icon_path` | `String` | Optional `@export_file("*.png", "*.webp", "*.svg")` icon path |
| `behavior_params` | `Dictionary` | Per-behavior typed parameter sub-dictionaries validated at load time |
| `tags` | `Array[String]` | Classification tags (`"shooter"`, `"producer"`, `"defensive"`, `"explosive"`, etc.) |

### 5.2 `ProjectileData` (`projectile_data.gd`)
| Field | Type | Semantics & Units |
|---|---|---|
| `id` | `String` | Unique snake_case ID |
| `display_name` | `String` | Human-readable label |
| `damage` | `float` | Primary direct-hit damage (`>= 0.0`). When a projectile carries `explode_on_hit` (e.g. `super_cherry_bomb`), the explosion AoE (`explosion_damage`) is the sole damage authority and applies **once** to all targets inside `radius_cells` (including the impact target — never double-counted as direct + splash). |
| `speed_cells_per_sec` | `float` | Horizontal travel velocity in **lawn cells per second** (`> 0.0`) |
| `splash_radius_cells` | `float` | AoE splash radius in cells (`0.0` = single-target) |
| `splash_damage_ratio` | `float` | Fraction of `damage` dealt to secondary splash targets (`>= 0.0`) |
| `max_hits` | `int` | Total distinct zombies hit before despawn (`1` = single-hit, `> 1` = pierce, `-1` = infinite pierce) |
| `behaviors` | `Array[String]` | Validated against `PROJECTILE_BEHAVIOR_SCHEMAS` |
| `behavior_params` | `Dictionary` | Validated per-behavior parameters |
| `vfx_scene` | `String` | Optional `@export_file("*.tscn")` impact VFX path |

### 5.3 `FusionRecipe` (`fusion_recipe.gd`)
| Field | Type | Semantics & Units |
|---|---|---|
| `id` | `String` | Unique stable recipe ID used for Almanac save persistence |
| `base_plant_id` | `String` | Existing/primary `PlantData.id` |
| `catalyst_plant_id` | `String` | Catalyst `PlantData.id` |
| `result_plant_id` | `String` | Resulting hybrid `PlantData.id` |
| `hp_inheritance_mode` | `HpInheritanceMode` | Enum governing post-fusion HP calculation |
| `vfx_scene` | `String` | Optional `@export_file("*.tscn")` fusion burst VFX path |
| `is_symmetric` | `bool` | If `true`, `(base, catalyst)` and `(catalyst, base)` both resolve to this recipe |
| `unlock_level` | `int` | Minimum Adventure level (`>= 1`) |
| `almanac_hint` | `String` | Short Fusion Almanac hint |
| `fusion_bonus_hp` | `float` | Optional flat bonus HP added after inheritance formula (clamped to `result_max_hp`) |
| `on_fuse_event` | `String` | Optional catalyst side-effect key (`""`, `"cherry_explode_1800"`, `"preserve_arm_timer"`) matching PvZ Fusion 4.2 `CreatePlant.MixEvent` |

#### Deterministic HP Inheritance Contract (`FusionRegistry.compute_inherited_hp`)
For **both** directed and symmetric fusions, **the existing plant already planted on the lawn tile is always the HP owner** (`existing_current_hp`, `existing_max_hp`), while the newly placed seed card is the catalyst (`catalyst_max_hp`). After computing the mode value, `fusion_bonus_hp` is added and the result is clamped to `[min(1.0, result_max_hp), result_max_hp]` (never overheals past `result_max_hp`; non-finite `result_max_hp` or `<= 0.0` returns `0.0`; dead plants cannot fuse):

| Mode | Formula (before `+ fusion_bonus_hp` and `clamp(min(1.0, result_max_hp), result_max_hp)`) |
|---|---|
| `FULL_HEAL` | `result_max_hp` |
| `PRESERVE_RATIO` | `clamp(existing_current_hp / existing_max_hp, 0.0, 1.0) * result_max_hp` |
| `ADDITIVE_DELTA` | `existing_current_hp + (result_max_hp - existing_max_hp)` |
| `PRESERVE_FLAT` | `existing_current_hp` |
| `ADDITIVE_CATALYST` | `existing_current_hp + catalyst_max_hp` |

*(Verified in Phase 0 `docs/evidence/code_analysis.md` §1.4: PvZ Fusion 4.2's `CreatePlant.CheckMix` → `CreatePlant.SetPlant` destroys the base plant with `DieReason.ByMix = 2` and initializes the fused plant at 100% `FULL_HEAL`.)*

#### Directional `on_fuse_event` & State Transfer Semantics
Even when `is_symmetric = true` allows either planting order to match a recipe, `on_fuse_event` evaluates **directionally** against the actual existing base plant vs. placed catalyst card:
- **`"cherry_explode_1800"`**: Triggers an immediate `1800` damage 3×3 explosion (matching `CreatePlant.MixEvent`) **only when `cherry_bomb` is the placed catalyst card** (and explicitly skipped for `sun_bomb` so it plays its own `1.0s` fuse + sun-conversion explosion without double-detonating).
- **`"preserve_arm_timer"`**: Transfers the existing base plant's remaining `armed_landmine` countdown (clamped to `>= 0.5s`) **only when both the existing base plant and the resulting fused plant carry the `armed_landmine` behavior** (e.g., `potato_mine + sunflower -> sun_mine`). If either side lacks `armed_landmine`, this event is a no-op (and recipes producing non-landmine hybrids such as `potato_nut` and `pea_mine` leave `on_fuse_event = ""`).

### 5.4 `ZombieData` (`zombie_data.gd`)
| Field | Type | Semantics & Units |
|---|---|---|
| `id`, `display_name` | `String` | Unique ID & display name |
| `max_hp` | `float` | Core body HP (`>= 1.0`) |
| `armor_hp`, `armor_type` | `float`, `String` | Primary headgear/armor HP & category (`"none"`, `"cone"`, `"bucket"`, `"helmet"`, `"fusion_armor"`, etc.) |
| `second_armor_hp`, `second_armor_type` | `float`, `String` | Optional handheld shield/secondary armor HP & category (`"screen_door"`, `"newspaper"`, `"shield"`) |
| `move_speed` | `float` | Horizontal walk speed in **lawn cells per second** (`>= 0.0`) |
| `dps` | `float` | Derived summary bite DPS at `1.0×` speed (`74.07`). Actual bite cadence and per-bite damage are governed authoritatively by `ability_params.eat_plant` (`bite_cycle_duration = 1.35s`, `bite_event_offsets = [0.3333, 1.1]`, `bite_damage = 50.0`, mean `bite_interval = 0.675s`). |
| `abilities` | `Array[String]` | Validated against `ZOMBIE_ABILITY_SCHEMAS` |
| `is_hybrid` | `bool` | `true` for PvZ Fusion hybrid zombie archetypes |
| `limb_drop_thresholds` | `Array[float]` | Strictly descending ratios in `(0.0, 1.0)` for arm/head/damage visual stages |
| `ability_params` | `Dictionary` | Validated per-ability parameters |
| `spawn_weight`, `min_wave`, `threat_cost` | `int` | Procedural wave selection parameters |
| `scene_rig_path`, `description` | `String` | Optional rig path & Almanac text |

### 5.5 `LevelData`, `WaveData`, `SpawnEntry` (`level_data.gd`, `wave_data.gd`, `spawn_entry.gd`)
- **`LevelData`**: `level_number`, `starting_sun` (default `500`), `wave_count` (validated `== spawn_timeline.size()`), `spawn_timeline: Array[WaveData]`, `difficulty_multiplier`, `unlocked_plants: Array[String]`, plus `level_id`, `display_name`, `biome`, `lane_count` (5), `col_count` (9), `first_wave_delay` (`15.0s`), `wave_advance_hp_ratio` (`0.40`), `wave_advance_hp_ratio_max` (`0.65`), `wave_min_interval` (`4.2s`), `wave_early_advance_delay` (`1.8s`), `wave_max_interval` (`30.0s`), `flag_wave_delay` (`5.0s`), `sun_drop_interval` (`7.5s`), `second_armor_hp_weight` (`0.2`), `allowed_zombies`.
- **`WaveData`**: 1-based `wave_index`, `is_flag_wave`, `delay_seconds` (max timer relative to this wave's start; `0.0` inherits `LevelData.wave_max_interval`), `hp_advance_threshold` (`-1.0` inherits `[wave_advance_hp_ratio, wave_advance_hp_ratio_max]`, `0.0` enforces 100% wave kill for early advancement as on pre-huge Wave 9/19), `points_budget` (regular wave spawn budget; on `is_flag_wave = true`, the guaranteed `FlagZombie` is **outside** `points_budget`, matching `InitZombieList.InitZombie`'s `Flag + 32` budget), `spawns: Array[SpawnEntry]`.
- **Dynamic Wave-Advancement & Final-Wave Contract**:
  1. **Wave HP Denominator & Threshold Sampling**: On wave start, `WaveManager` computes `initial_wave_hp` across **all spawned + pending unspawned zombies** belonging to that wave (`body + armor1 + second_armor_hp_weight * armor2`) and samples the early-advance trigger ratio **once** from `[get_effective_hp_threshold(wave), get_effective_hp_threshold_max(wave)]`.
  2. **Non-Final Waves (`wave_index < wave_count`)**: A wave advances at **`min(effective_max_delay, early_hp_trigger)`**. Once `elapsed >= wave_min_interval` (`4.2s`) and `remaining_wave_hp <= initial_wave_hp * sampled_threshold`, the remaining countdown is clamped to `min(remaining_timer, wave_early_advance_delay [1.8s])`. On Wave 9 (`hp_advance_threshold = 0.0`, `delay_seconds = 30.0`), early advance requires **100% of Wave 9 zombies killed** (otherwise the `30.0s` max timer forces progression), followed by `flag_wave_delay = 5.0s` warning buildup before Wave 10 spawns.
  3. **Final Wave (`wave_index == wave_count`)**: Never advances or completes on timer — level victory fires **only** after all pending `SpawnEntry` counts have spawned **and** every active zombie across all lanes is dead.
- **`SpawnEntry`**: `zombie_id`, `count` (`>= 1`), `lane` (`-1` = dynamic random valid lane `0..lane_count-1`, or fixed lane index), `delay_offset` (seconds after wave start for first zombie), `spawn_interval` (seconds between consecutive spawns when `count > 1`; `0.0` = burst).

---

## 6. Modular Behavior Component Pattern (Zero Core Engine Edits)

Entities in Phase 2 are thin shell nodes (`PlantEntity`, `ZombieEntity`, `ProjectileEntity`) whose runtime logic is composed dynamically at spawn time from `PlantData.behaviors` / `ZombieData.abilities` / `ProjectileData.behaviors`:

1. **Behavior Factory Mapping**: A single `BehaviorFactory` table maps string IDs (e.g., `"shoot_projectile"`, `"produce_sun"`, `"explode_on_death"`, `"sun_on_hit"`) to modular `Node` scripts under `res://scripts/behaviors/`.
2. **Typed Base Contract, Damage Interception & Removal Reason Guard**: Every behavior script extends a thin `EntityBehavior` (`Node`) base class receiving `(entity, data, params: Dictionary, sim_context)` on initialization, with explicit fixed-tick and combat hooks:
   - `on_sim_tick(delta: float)` — authoritative per-tick behavior update.
   - `on_before_damage(ctx: DamageContext)` — receives a typed `DamageContext` (`damage_type: String`, `amount: float`, `source_entity_id: int`, `cancel: bool`) **before** HP subtraction, allowing behaviors such as `cherry_heal` to intercept `"cherry_explode"` damage, set `ctx.cancel = true` when `immune_to_cherry` is active, and heal `+heal_amount` cleanly.
   - `on_damaged(amount: float)` — post-damage hook (stage threshold cracks, `sun_on_damage`, `spawn_potato_on_damage`).
   - `on_explosion_resolved(hit_targets: Array, killed_targets: Array)` — invoked once after an explosion/detonation settles so `sun_bomb`'s `sun_on_explode` grants `sun_amount` (`+25`) per distinct target in `hit_targets` (plus `bonus_per_kill` per entry in `killed_targets`).
   - `on_death(reason: String)` & `on_hit_target(target)` — lifecycle and impact hooks.
   - **Combat Death / Detonation vs. Fusion/Shovel**: Only `reason == "killed"` or combat self-detonation `reason == "detonated"` (e.g., `sun_mine` triggering on a zombie to award its `+50` death sun) invokes `on_death()`. Removing a plant with `reason == "fused"` (`DieReason.ByMix`) or `reason == "shoveled"` **never** triggers death explosions or death sun bursts.
   - **Immediate `is_dead` Guard**: The instant an entity's HP reaches `<= 0.0` (or it detonates), `entity.is_dead = true` is set synchronously before queuing deferred tick-end cleanup—preventing a doomed entity from firing, biting, or re-triggering `on_death()` during the remainder of the tick.
   - **Authoritative Simulation Timers**: All attack cycles, projectile windup delays (`0.3333s` Peashooter-family, `0.75s` Pea-Nut), sun production intervals, and zombie bite events (`ability_params.eat_plant`: `bite_cycle_duration = 1.35s`, `bite_event_offsets = [0.3333, 1.1]`, `bite_damage = 50.0`) are driven exclusively by `LaneSimulator` fixed-tick accumulators. Presentation `AnimationPlayer` clips are triggered one-way from simulation events so missing clips or speed changes never duplicate or drop attacks.
   - **Per-Plant Hit Counter & Explosion Sun Authority**: `small_sun_pea`'s `drop_sun_on_hit` (`hits_required = 3`) increments a hit counter stored on the **firing `PlantEntity`** (matching `Bullet_smallSun` in PvZ Fusion 4.2, since `max_hits = 1` despawns each projectile on impact). `sun_bomb`'s `sun_on_explode` grants `sun_amount = 25` per zombie damaged (`bonus_per_kill = 0` by default to avoid double-counting kills).
3. **Load-Time Schema Safety**: `GameDataLoader` validates every behavior name and every key/value type in `behavior_params` / `ability_params` against `PLANT_BEHAVIOR_SCHEMAS`, `PROJECTILE_BEHAVIOR_SCHEMAS`, and `ZOMBIE_ABILITY_SCHEMAS`. Typos or mismatched types fail immediately at load time rather than silently doing nothing in combat.
4. **Adding a New Fusion (e.g. Pea-Sunflower-Mine)**:
   - Add projectile (if new), plant entry, and `FusionRecipe` entry to `res://data/game_data.json`.
   - Reuse existing behavior IDs (`["shoot_projectile", "produce_sun", "explode_on_death"]`) OR drop one new self-contained behavior script in `res://scripts/behaviors/` and register its schema key.
   - **Zero edits** to `LawnGrid`, `LaneSimulator`, `WaveManager`, or `FusionRegistry`.

---

## 7. Lane-Indexed Collision Architecture (60 FPS on iOS)

PvZ Fusion battles routinely feature 50+ zombies and 100+ simultaneous projectiles across 5 lanes. Instead of running Godot's general-purpose 2D physics server broadphase (`Area2D` overlap pairs), Phase 2 combat uses a **centralized 1D lane-indexed spatial simulator**:

### Design Contract
- **Per-Lane Buckets & Faction Targeting**: `LaneSimulator` maintains `lanes[0..lane_count-1]` buckets for active plants (indexed directly by `col: 0..8`), active zombies, and active projectiles. Every projectile stores:
  - `faction: Faction` (`PLANT` targets zombies; `ZOMBIE` targets plants, supporting hybrid shooters such as `peashooter_zombie`'s leftward `zombie_pea`).
  - `pos_cell: Vector2` (`x = col_space`, `y = lane_space`) and `vel_cell: Vector2` (`(vx, 0.0)` for straight rightward/leftward shots; `(vx, vy)` for angled/free bursts such as `pea_mine`'s 36-way `radial_burst_on_death`).
- **Canonical Cell-Coordinate Space**: Simulation runs in normalized cell coordinates (`x_cell ∈ [0.0, 9.0]`, `lane_index ∈ [0..4]`; zombies spawn at `x_cell ≈ 9.9` and breach the house at `x_cell < 0.0`). Visual `Node2D.position` is strictly derived from `(pos_cell.x, pos_cell.y)` via `LawnGrid.cell_to_world()`.
- **Deterministic Swept Collision (1D Fast Path + Cross-Lane Extension)**:
  - Every fixed tick (`1/60 s`), zombies in each lane are sorted ascending by `x_cell` with a deterministic tie-breaker (`entity_id`), and `is_dead` entities are skipped immediately.
  - **Straight Projectiles (`vel_cell.y == 0.0`)**: Sweep the 1D interval `[min(prev_x, next_x), max(prev_x, next_x)]` strictly within `lane_index` against opposing-faction targets (`PLANT` → zombies in `lane_index`; `ZOMBIE` → occupied plant cells in `lane_index`, accounting for relative zombie motion and hitbox half-widths), guaranteeing **zero tunneling** in either direction.
  - **Angled / Radial Projectiles (`vel_cell.y != 0.0`)**: Sweep the 2D segment `prev_pos -> next_pos` only across lanes overlapped by `[floor(min(prev_y, next_y)) .. ceil(max(prev_y, next_y))]`, clamped to `0..lane_count - 1`.
  - **Piercing**: `max_hits > 1` or `-1` tracks a per-projectile `hit_entity_ids` set so a projectile never damages the same target twice.
  - **AoE Geometry Contract**: Explosions/splash query only `clamp(lane - lane_span, 0, lane_count - 1) .. clamp(lane + lane_span, 0, lane_count - 1)`:
    - **Circular Euclidean AoE** (`hypot(dx_cell, d_lane) <= radius_cells`): used by `armed_landmine` (`potato_mine` `0.74`, `cherry_mine` `1.0`), `spawn_potato_on_damage` (`1.0`), and `super_cherry_bomb` (`1.0`).
    - **3×3 Grid / Chebyshev Box AoE** (`abs(dx_cell) <= radius_cells` and `abs(d_lane) <= lane_span`): used by `cherry_bomb`, `sun_bomb`, `cherry_nut` (`radius_cells = 1.5`, `lane_span = 1`).
  - **Deferred Removal**: Entities marked `is_dead = true` during a tick are removed cleanly at tick end, guaranteeing safe iteration and deterministic ordering.
- **Why Not Per-Lane `Area2D` Masks?** While Godot's 32 physics layers can fit 5 lanes × 3 factions (15 layers), encoding lane identity into physics bitmasks complicates lane-switching zombies, 3×3 AoE explosions, and deterministic hit ordering, while adding unnecessary physics-server transform sync overhead for every moving projectile node. Touch picking (sun orbs, lawn tiles) uses direct mathematical rect/circle checks in `TouchInputController`—zero physics bodies required in the core combat loop.

---

## 8. Viewport, Grid Scale Math, SafeArea & Mobile Touch Ergonomics

### 8.1 Multi-Aspect Layout (`1920x1080`, `canvas_items`, `expand`)
Under `stretch/mode="canvas_items"` and `stretch/aspect="expand"`:
- **16:9 Reference (`1920×1080`)**: Logical canvas = `1920×1080`.
- **Modern iPhone (`19.5:9`, e.g. iPhone 15/16 Pro `2556×1179`)**: Height anchors to `1080`, width expands to `~2341×1080` (`+210 px` horizontal overscan on left/right—showing the house porch/mowers on the left and zombie spawn runway on the right).
- **iPad (`4:3`, e.g. `2048×1536`)**: Width anchors to `1920`, height expands to `1920×1440` (`+180 px` vertical yard/sky margin top/bottom).

### 8.2 Playable 5×9 Lawn Board Geometry (Aligned 1:1 with Phase 0 Evidence)
The playable 5×9 grid is anchored inside a dedicated centered **Board Rect** so extra aspect-ratio space **never** alters gameplay distances, cell proportions, or projectile travel time:
- **Verified PvZ Fusion 4.2 Reference Ratios** (`code_analysis.md` §3.3 & `asset_analysis.md` §3.2):
  - Unity Camera `orthographic_size = 5.0` → visible height `10.0` Unity units (`108.0 px / Unity unit` at `1920×1080` `Expand`).
  - Verified 5-row cell size (`GameAPP.const_x/const_y` and `GridMap.m_CellSize`): **`1.35 × 1.67` Unity units** (**W:H aspect ratio = `0.8084 : 1`**).
  - Exact pixel mapping at `1920×1080`:
    - **Cell Width**: `1.35 × 108 = 145.8 px` → **`146 px`** (`9 cols = 1314 px`)
    - **Cell Height**: `1.67 × 108 = 180.36 px` → **`180 px`** (`5 rows = 900 px`, `W:H = 0.8111`, within 0.3% of original)
    - **Vertical framing**: `140 px` top HUD bar clearance + `900 px` 5-row lawn + `40 px` bottom home-indicator margin = `1080 px`.
    - **Horizontal framing**: Centered `1314 px` board (`x = [303..1617]` in `1920` reference space), leaving `303 px` on the left for porch/lawnmowers (`mower_x = -6.0`, lose edge `X = -7.45`) and `303 px` on the right for zombie spawn runway (`spawn_x = +9.9`, plant max vision `X = +8.35`). On 19.5:9 iPhones (`~2341×1080`), extra overscan widens left/right margins naturally while preserving exact 5×9 cell coordinates.

### 8.3 iOS SafeArea Conversion Contract (Notch / Dynamic Island / Home Indicator)
Godot 4.3/4.4 `DisplayServer.get_display_safe_area()` returns a `Rect2i` already scaled into native display pixels (do **not** apply `DisplayServer.screen_get_scale()` again). To inset both `SafeAreaRoot` (HUD) and `SafeAreaAlmanacRoot` (Fusion Almanac overlay) cleanly across all stretch ratios:
1. Keep an unpadded full-viewport `CanvasLayer` root `Control` (`ViewportBounds` / `OverlayViewportBounds`, anchors `0..1`, offsets `0`).
2. Transform `Vector2(safe_rect.position)` and `Vector2(safe_rect.end)` from screen space to `ViewportBounds` local space via `var inv_xform: Transform2D = viewport_bounds.get_screen_transform().affine_inverse()`.
3. Clamp `safe_min` / `safe_max` against `Rect2(Vector2.ZERO, viewport_bounds.size)`, round inward, and apply Godot `Control` full-rect anchor offsets explicitly:
   - `safe_root.offset_left = ceilf(safe_min.x)` (`>= 0.0`)
   - `safe_root.offset_top = ceilf(safe_min.y)` (`>= 0.0`)
   - `safe_root.offset_right = floorf(safe_max.x) - viewport_bounds.size.x` (`<= 0.0`, inward inset from right anchor `1.0`)
   - `safe_root.offset_bottom = floorf(safe_max.y) - viewport_bounds.size.y` (`<= 0.0`, inward inset from bottom anchor `1.0`)
4. Recompute on `_ready()`, `get_viewport().size_changed`, and `NOTIFICATION_APPLICATION_RESUMED` / orientation flips.

### 8.4 Mobile Touch Ergonomics & Input Ownership Contract
- **Minimum Touch Targets**: On a modern 19.5:9 iPhone (`2556×1179` @ 3× = `393 pt` landscape height → `1080 / 393 = 2.748 logical px/pt`), Apple HIG's `44×44 pt` minimum equals **`121 logical px`**. Every HUD seed packet, shovel button, Almanac tab, and pause button must be **≥ `122×122` logical px** at `1920×1080`.
- **HUD vs. Lawn Ownership & Cross-Boundary Drag Forwarding**:
  - Passive full-screen layout containers (`ViewportBounds`, `SafeAreaRoot`, `BannerOverlay`, `OverlayViewportBounds`, `SafeAreaAlmanacRoot`) are strictly set to `MOUSE_FILTER_IGNORE` so non-interactive HUD area never blocks lawn input; only interactive widgets (`SeedPacket`, shovel, Almanac/pause buttons) use `MOUSE_FILTER_STOP` (receiving taps via `emulate_mouse_from_touch=true`).
  - Pure lawn gestures (tap-to-place after arming a seed, swipe-to-collect sun, tap-shovel) are admitted via `TouchInputController._unhandled_input()` using `InputEventScreenTouch` / `InputEventScreenDrag`, tracking each accepted finger by `event.index` until release or `NOTIFICATION_APPLICATION_FOCUS_OUT` cancellation.
  - **Continuous Seed-Card Drag Forwarding**: Because Godot retains GUI touch capture on a `SeedPacket` (`Control`) for the entire lifetime of a drag that started on the card (so neither drag moves nor release are delivered to `_unhandled_input()`), `SeedPacket._gui_input()` handles the full drag lifecycle: once movement exceeds a `10 pt` (`~28 logical px`) touch slop threshold, the card suppresses normal click activation and **continuously forwards** drag start, drag move, and drag end/cancel via typed `EventBus` signals (`seed_drag_started`, `seed_drag_moved`, `seed_drag_ended`). `SeedPacket` converts card-local `event.position` to viewport canvas coordinates via `get_global_transform_with_canvas() * event.position`, and `TouchInputController` converts viewport coordinates to lawn world/grid space via the `WorldRoot` canvas/camera inverse transform.
- **Core Gestures**:
  - **Tap-to-Plant / Tap-to-Fuse**: Tap a seed packet → tap an empty tile to plant, or tap an occupied tile with a valid recipe (`FusionRegistry.can_fuse(...)`) to fuse. While a seed is armed, all fusible occupied tiles display a subtle fusion-ready highlight halo.
  - **Drag-and-Drop Planting & Fusion**: Drag directly from a seed packet onto the lawn; the ghost preview is offset **`-72 logical px` along Y (`Vector2(0, -72)`, upward in Godot 2D**, `~0.40` cell) so the player's thumb never occludes the target cell or fusion preview silhouette. Dropping outside the grid or back over the seed bar cancels cleanly without spending sun.
  - **Swipe-to-Collect Sun**: Dragging a finger across the lawn with no seed/shovel active sweeps a generous `~96 logical px` (`~0.65` cell) collection radius, auto-collecting every sun orb touched in a single fluid swipe.
  - **Shovel Mode**: Dedicated high-contrast shovel toggle (or drag-shovel) with explicit confirmation highlight on the hovered cell and a cancel zone outside the lawn to prevent accidental plant deletion on small screens.

---

## 9. Visual Rig & Shader Hooks (Phase 2 Placeholder → Phase 3 `Skeleton2D` Ready)

Every plant and zombie presentation node mounts a standardized visual rig subtree so Phase 2 starts with fast `Sprite2D` placeholders and Phase 3 swaps in articulated `Skeleton2D` + `Polygon2D` puppets with **zero gameplay script changes**:

```text
EntityRoot (Node2D)
├── RigRoot (Node2D)                         # Standardized visual container (flipped/scaled uniformly)
│   ├── VisualPivot (Node2D)                 # Ground-contact pivot at bottom-center of lawn cell
│   │   ├── PlaceholderSprite (Sprite2D)     # [Phase 2] Swapped out for Skeleton2D + Bone2D + Polygon2D in Phase 3
│   │   └── AnimationPlayer                  # Standardized clip names: "idle", "attack", "walk", "eat", "hit", "death"
│   ├── MuzzleMarker (Marker2D)              # Exact projectile spawn world offset
│   ├── FusionAuraAnchor (Marker2D)          # Fusion burst & hybrid glow particle anchor
│   └── VfxAnchor (Marker2D)                 # Hit-sparks / status icon anchor (chill, burn, stun)
└── HealthBarAnchor (Marker2D)               # Optional compact damage bar / armor indicator anchor
```

- **Unified Hit-Flash Shader Hook (Verified Phase 0 Formula)**: All entity visuals share one compiled `Shader` (`res://assets/shaders/hit_flash.gdshader`) exposing `_Brightness` (matching `Shader Graphs/Brightness` in `data.unity3d` `pid=4436` and `Core.GameMaterial.SetBrightness`), clamped to `[1.0, 4.0]` (baseline `1.0`). Each entity uses either a **per-entity `ShaderMaterial` instance** (duplicated on spawn) or a shared `ShaderMaterial` with a Godot 4 `instance uniform float _Brightness = 1.0;` updated via `CanvasItem.set_instance_shader_parameter(&"_Brightness", value)` so flashing one unit never flashes every other unit simultaneously. Damage triggers a **`0.20s`** countdown driving **`_Brightness(t) = 15.0 * t + 1.0`** (`4.0 → 1.0` linearly over 12 frames @ 60 Hz); producer sun-glow pulses smoothly via `(125 - floor(sin(t * 4π) * 75)) * 0.02` (`2 Hz`).
- **Animation Synchronization Contract (Simulation-Driven)**: `LaneSimulator`'s fixed-tick timers are the **sole authority** for projectile firing, bomb detonation, landmine rise completion, and zombie bites (matching Phase 0 verified windup timings: `0.3333s` in `0.50s` shoot clip for Peashooter/Sun-Pea/Cherry-Pea/Pea-Mine; `0.75s` in `1.0s` clip for Pea-Nut; `1.0s` fuse for Cherry Bomb/Sun-Bomb; `0.8333s` rise for Potato Mine; `0.3333s` & `1.10s` in `1.35s` zombie attack clip). Visual `AnimationPlayer` states are triggered **from** simulation events (one-way) so missing placeholder clips or animation speed scaling never duplicate or drop gameplay attacks.

---

## 10. Phase 0 Reverse-Engineering Evidence Alignment & `game_data.json` Summary

All numbers in `pvz_fusion_godot/data/game_data.json` are traced directly to Phase 0 reports ([code_analysis.md](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/code_analysis.md) and [asset_analysis.md](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/asset_analysis.md)):

### 10.1 Master Catalog Coverage (`res://data/game_data.json`)
- **Projectiles (7)**: `pea` (`20 dmg`, `4.444 cells/s`), `small_sun_pea` (`30 dmg`, `+5 sun` every 3rd hit), `cherry_pea` (`40 dmg`), `rolling_nut` (`20 dmg`, `1.778 cells/s`, `max_hits = -1` infinite pierce), `potato_pea` (`30 dmg`), `super_cherry_bomb` (`300 dmg`, `1.0`-cell splash), `zombie_pea` (`20 dmg`, leftward).
- **Base Plants (5)**: `peashooter` (100 sun, 7.5s CD, 300 HP, 1.5s), `sunflower` (50 sun, 7.5s CD, 300 HP, 25 sun/25s), `cherry_bomb` (150 sun, 50s CD, 300 HP, 1800 ash 3×3), `wall_nut` (50 sun, 30s CD, 4000 HP), `potato_mine` (25 sun, 30s CD, 300 HP, 15s arm, 1800 blast).
- **Hybrid Fusions (11) & Symmetric Recipes (11)**: All 10 Base-5 cross-pair fusions (`pea_sunflower` / Sun-Pea, `pea_nut` / Pea-Nut, `cherry_shooter` / Cherry-Pea, `cherry_nut` / Explosive-Nut, `potato_nut`, `sun_nut`, `sun_bomb`, `pea_mine`, `sun_mine`, `cherry_mine`) plus Tier-2 `super_cherry_shooter` (`cherry_shooter + cherry_bomb`). Every recipe uses `hp_inheritance_mode = "FULL_HEAL"` and `is_symmetric = true`; Cherry-catalyst recipes (excluding `sun_bomb`) set `on_fuse_event = "cherry_explode_1800"`, `recipe_sun_mine` sets `on_fuse_event = "preserve_arm_timer"`, and all other recipes leave `on_fuse_event = ""`.
- **Zombies (6)**: `normal_zombie` (`270 HP`, `0.1256 cells/s` walk / `0.1527` walk2), `flag_zombie` (`270 HP`, `0.3053 cells/s` base clip), `cone_zombie` (`270 + 370 armor`, `0.1256 cells/s`), `bucket_zombie` (`270 + 1100 armor`, `0.1215 cells/s`), `polevaulter_zombie` (`720 HP`, `0.3037 cells/s` sprint → `0.0793 cells/s` post-vault via `×0.2612`), and hybrid `peashooter_zombie` (`270 HP`, `is_hybrid = true`, `0.1527 cells/s`, shoots `zombie_pea` every 1.5s for 20 dmg). All walk speeds are directly decoded from Unity `StreamedClip` root-motion curves (`asset_analysis.md` §4.1.1, scaled at runtime by `theOriginSpeed ∈ [1.0, 1.4]`), and all bite at verified `50 dmg` × 2 per `1.35s` attack clip (`74.07` base DPS at `1.0×` speed, scaling to `74.1–103.7 DPS`).
- **Levels (2 included; Levels 3–5 ready)**:
  - **Adventure 1-1 (`adventure_1_1`)**: 10 waves, `starting_sun = 500`, `sun_drop_interval = 7.5s`, `first_wave_delay = 15.0s`, `wave_max_interval = 30.0s`, `wave_min_interval = 4.2s`, `wave_early_advance_delay = 1.8s`, `flag_wave_delay = 5.0s`, `wave_advance_hp_ratio ∈ [0.40, 0.65]` (Wave 9 overridden to `0.0` pre-huge rule), exact Normal-difficulty (`difficulty=2`, `mult=5`) point budgets `[1, 3, 5, 6, 8, 10, 11, 13, 15, Flag + 32]`.
  - **Adventure 1-2 (`adventure_1_2`)**: 10 waves introducing `cone_zombie` (cost 2) on the exact same verified point budgets.
  - **Adventure 1-3..1-5 Readiness**: Levels 3 (`+bucket_zombie`, 10 waves), 4 (`normal + cone + polevaulter`, 20 waves), and 5 (`normal + cone + bucket + peashooter_zombie`, 20 waves) already have all zombie definitions present in `game_data.json` and require only adding `levels[]` JSON entries.

### 10.2 Explicit Remaining Gaps Ledger
In strict compliance with zero-fabrication verification:
1. **`FlagZombie` C# `animator.speed` Runtime Scalar**: Base `StreamedClip` root-motion speed (`0.4122 u/s = 0.3053 cells/s` at clip speed `1.0`) is verified in `asset_analysis.md` §4.1.1; any additional C# runtime speed multiplier on `FlagZombie` was not disassembled separately.
2. **Optional Phase 2 `vfx_scene` Paths (`res://scenes/vfx/*.tscn`)**: Planned Godot scene paths matching extracted Unity VFX prefabs (`PeaSplat`, `CherrySplat`, `Splat_sun`, `WhiteBombCloud`/`Dirt`, `BombCloud`); `GameDataLoader` validates their `res://` syntax as errors and reports missing Phase 2 files as non-blocking Phase 1 warnings.

---

## 11. Verification & Acceptance Checklist (Phase 1)

1. **Headless Clean Import & Syntax Check** (when Godot 4.3/4.4 binary is available):
   ```powershell
   godot --headless --path pvz_fusion_godot --import
   godot --headless --path pvz_fusion_godot --script res://tests/validate_game_data.gd
   ```
2. **Static Schema & Cross-Reference Audit**: Zero mismatched JSON keys, zero broken plant/projectile/zombie/recipe IDs, strict static typing across 100% of `.gd` files, zero Phase 2 gameplay `.tscn` scenes or runtime loop scripts.
3. **Negative & Round-Trip Verification**: Confirm malformed JSON fails loudly with structured field paths, `compute_inherited_hp()` satisfies all 5 modes, `GameCatalog` round-trips cleanly via `.tres`, and Almanac discovery state serializes/deserializes cleanly.
