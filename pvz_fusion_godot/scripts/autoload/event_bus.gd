extends Node

## Global typed EventBus Autoload decoupling the Node2D Lawn simulation world
## from CanvasLayer/Control HUD screens, the Fusion Almanac, and Audio/VFX listeners.
##
## Architectural boundary:
## - Use EventBus strictly for cross-system notifications and UI requests.
## - Never route high-frequency inner-loop projectile hit resolution through global
##   synchronous signals (handle combat hits inside the centralized LaneSimulator).

# --- Sun & Economy ---
signal sun_changed(new_total: int, delta: int)
signal sun_collected(amount: int, world_position: Vector2)
signal sun_spent(amount: int, plant_id: String)
signal sun_hud_target_updated(viewport_position: Vector2)

# --- Plant Food (PvZ2 Super-Abilities) ---
signal plant_food_changed(current_count: int, max_count: int)
signal plant_food_selected(is_active: bool)
signal plant_food_drag_started(pointer_index: int, viewport_position: Vector2)
signal plant_food_drag_moved(pointer_index: int, viewport_position: Vector2)
signal plant_food_drag_ended(pointer_index: int, viewport_position: Vector2, cancelled: bool)
signal plant_food_activated(entity_id: int, plant_id: String, lane: int, col: int)
signal plant_food_hud_target_updated(viewport_position: Vector2)

# --- Seed Selection, Planting, Shovel & Fusion ---
signal seed_selected(plant_id: String)
signal seed_selection_cleared()
signal seed_drag_started(plant_id: String, pointer_index: int, viewport_position: Vector2)
signal seed_drag_moved(plant_id: String, pointer_index: int, viewport_position: Vector2)
signal seed_drag_ended(plant_id: String, pointer_index: int, viewport_position: Vector2, cancelled: bool)
signal seed_cooldown_updated(plant_id: String, remaining_sec: float, total_sec: float)
signal shovel_toggled(is_active: bool)
signal plant_placed(entity_id: int, plant_id: String, lane: int, col: int)
signal plant_removed(entity_id: int, plant_id: String, lane: int, col: int, reason: String)
signal plant_fused(
	entity_id: int,
	recipe_id: String,
	base_plant_id: String,
	catalyst_plant_id: String,
	result_plant_id: String,
	lane: int,
	col: int
)
signal fusion_preview_updated(is_valid: bool, lane: int, col: int, result_plant_id: String)
signal fusion_rejected(
	lane: int,
	col: int,
	base_plant_id: String,
	catalyst_plant_id: String,
	reason: String
)

# --- Combat & Entity Lifecycle Notifications (Presentation / HUD / Audio) ---
signal plant_damaged(entity_id: int, lane: int, col: int, current_hp: float, max_hp: float)
signal plant_died(entity_id: int, plant_id: String, lane: int, col: int)
signal zombie_spawned(entity_id: int, zombie_id: String, lane: int)
signal zombie_damaged(
	entity_id: int,
	lane: int,
	current_hp: float,
	max_hp: float,
	armor_hp: float
)
signal zombie_died(entity_id: int, zombie_id: String, lane: int, world_position: Vector2)
signal lane_mower_triggered(lane: int)

# --- Level, Wave & Match Flow ---
signal level_loaded(level_number: int, level_id: String)
signal level_intro_stage_changed(stage: String)
signal level_start_requested(level_number: int)
signal level_retry_requested()
signal level_select_requested()
signal wave_started(wave_index: int, total_waves: int, is_flag_wave: bool)
signal huge_wave_approaching(wave_index: int)
signal final_wave_approaching()
signal wave_progress_changed(current_wave: int, total_waves: int, progress_ratio: float)
signal level_completed(level_number: int, unlocked_plants: PackedStringArray)
signal level_failed(level_number: int, breached_lane: int)
signal pause_toggled(is_paused: bool)
signal game_speed_changed(speed_multiplier: float)

# --- Fusion Almanac & Discovery ---
signal almanac_open_requested(initial_tab: String, focus_id: String)
signal almanac_closed()
signal fusion_discovered(recipe_id: String, result_plant_id: String)
signal entity_discovered(category: String, entity_id: String)

# --- Data Catalog Lifecycle ---
signal catalog_reloaded(is_valid: bool, error_count: int)

# --- Procedural Audio / SFX Requests ---
signal sfx_requested(sfx_name: String)
signal audio_mute_toggled(is_muted: bool)
