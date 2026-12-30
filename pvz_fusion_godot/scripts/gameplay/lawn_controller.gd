class_name LawnController
extends Node2D

## Master Phase 2 gameplay world coordinator (root of res://scenes/world/lawn.tscn).
## Owns the 5x9 LawnGrid, 60 Hz LaneSimulator, WaveManager + PvZ Fusion dynamic HP
## wave advancement, Fusion Engine, Sun Economy, Lawnmowers, and TouchInputController.
## 100% decoupled from CanvasLayer HUD/Almanac via EventBus and FusionRegistry.

const GRID_ORIGIN: Vector2 = Vector2(360.0, 175.0)
const CELL_SIZE: Vector2 = Vector2(142.0, 175.0)
const MOWER_X_CELL: float = -0.65
const BREACH_X_CELL: float = -1.15
const ZOMBIE_SPAWN_X_CELL: float = 9.4
const TOUCH_DRAG_Y_OFFSET: float = -72.0
const MAX_SUN: int = 50000
const SKY_SUN_AMOUNT: int = 25
const SUN_COUNTER_TARGET_WORLD: Vector2 = Vector2(108.0, 56.0)
const PLANT_FOOD_TARGET_WORLD: Vector2 = Vector2(114.0, 956.0)
const CORPSE_CLEANUP_SEC: float = 0.86

const MAX_PLANT_FOOD: int = 4
const STARTING_PLANT_FOOD: int = 1
const IRON_ARMOR_BONUS_HP: float = 4000.0
const PLANT_FOOD_WAVES: PackedInt32Array = [2, 5, 8, 10, 13, 16, 19, 20]

const CAMERA_HOME_POS: Vector2 = Vector2(960.0, 540.0)
const CAMERA_PAN_RIGHT_POS: Vector2 = Vector2(1260.0, 540.0)
const INTRO_PAN_OUT_SEC: float = 0.85
const INTRO_HOLD_ZOMBIES_SEC: float = 0.65
const INTRO_PAN_BACK_SEC: float = 0.85
const INTRO_READY_SEC: float = 0.50
const INTRO_SET_SEC: float = 0.50
const INTRO_PLANT_BANNER_SEC: float = 0.55

@export var enable_level_intro: bool = true

@onready var _camera: Camera2D = get_node_or_null("Camera2D") as Camera2D
@onready var _lawn_visuals: LawnVisuals = get_node_or_null("LawnVisuals") as LawnVisuals
@onready var _wave_manager: WaveManager = get_node_or_null("WaveManager") as WaveManager
@onready var _touch_input: TouchInputController = get_node_or_null("TouchInputController") as TouchInputController
@onready var _entities_layer: Node2D = get_node_or_null("EntitiesLayer") as Node2D
@onready var _mowers_container: Node2D = get_node_or_null("EntitiesLayer/MowersContainer") as Node2D
@onready var _plants_container: Node2D = get_node_or_null("EntitiesLayer/PlantsContainer") as Node2D
@onready var _zombies_container: Node2D = get_node_or_null("EntitiesLayer/ZombiesContainer") as Node2D
@onready var _projectiles_container: Node2D = get_node_or_null("EntitiesLayer/ProjectilesContainer") as Node2D
@onready var _sun_orbs_container: Node2D = get_node_or_null("EntitiesLayer/SunOrbsContainer") as Node2D
@onready var _vfx_manager: VfxManager = get_node_or_null("VfxManager") as VfxManager

var _grid: LawnGrid = LawnGrid.new()
var _sim: LaneSimulator = LaneSimulator.new()
var _sim_ctx: SimContext = SimContext.new()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _deterministic_mode: bool = false

var _current_level: LevelData = null
var _current_level_number: int = 0
var _level_active: bool = false
var _level_ended: bool = false
var _schedule_finished: bool = false
var _final_wave_banner_sent: bool = false
var _sim_time: float = 0.0

var _sun: int = 500
var _sky_sun_timer: float = 7.5
var _sun_hud_target_viewport: Vector2 = SUN_COUNTER_TARGET_WORLD
var _has_sun_hud_target: bool = false

# Plant Food state (PvZ2 super-abilities).
var _plant_food_count: int = STARTING_PLANT_FOOD
var _plant_food_selected: bool = false
var _plant_food_drag_active: bool = false
var _plant_food_drag_pointer_index: int = -1
var _plant_food_hud_target_viewport: Vector2 = PLANT_FOOD_TARGET_WORLD
var _has_plant_food_hud_target: bool = false
var _wave_plant_food_spawned: Dictionary = {}

# PvZ2 Intro Camera Pan + "READY... SET... PLANT!" state.
var _allow_intro_in_headless: bool = false
var _intro_active: bool = false
var _intro_stage: String = "complete"
var _intro_stage_timer: float = 0.0
var _intro_plant_banner_timer: float = 0.0
var _intro_preview_container: Node2D = null

# Entity registries indexed by LaneSimulator entity_id (plain Dictionary for Godot 4.3 compat).
var _plants_by_id: Dictionary = {}
var _zombies_by_id: Dictionary = {}
var _projectiles_by_id: Dictionary = {}
var _sun_orbs: Array[SunOrb] = []
var _plant_food_orbs: Array[PlantFoodOrb] = []
var _mowers: Array[LawnMower] = []
var _dying_corpses: Array[Dictionary] = []

# Seed cooldowns: plant_id -> float seconds remaining / total.
var _seed_cooldowns: Dictionary = {}
var _seed_cooldown_totals: Dictionary = {}

# Dynamic PvZ Fusion wave HP tracking.
var _current_wave_index: int = 0
var _wave_start_time: float = 0.0
var _wave_hp_initial: float = 0.0
var _wave_hp_threshold: float = 0.5
var _wave_early_triggered: bool = false
var _wave_pending_hp: Dictionary = {}

# Interactive selection / drag / shovel state.
var _selected_seed_id: String = ""
var _shovel_active: bool = false
var _drag_active: bool = false
var _drag_plant_id: String = ""
var _drag_pointer_index: int = -1
var _sun_swipe_active: bool = false
var _last_preview_cell: Vector2i = LawnGrid.INVALID_CELL
var _last_preview_state: String = "none"
var _last_preview_result_id: String = ""

var _event_bus_connected: bool = false
var _nodes_initialized: bool = false
var _shake_timer: float = 0.0
var _shake_duration: float = 0.20
var _shake_magnitude: float = 0.0
var _shake_phase: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_rng.randomize()
	_ensure_scene_nodes()
	_init_sim_context()
	_connect_internal_signals()
	_connect_event_bus()


func _is_gameplay_paused() -> bool:
	return is_inside_tree() and get_tree().paused


func _exit_tree() -> void:
	_disconnect_event_bus()
	stop_level()
	BlenderAtlasCache.clear_cache()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_reset_camera_shake()
			if _drag_active or _sun_swipe_active or _plant_food_drag_active:
				_drag_active = false
				_drag_plant_id = ""
				_drag_pointer_index = -1
				_plant_food_drag_active = false
				_plant_food_drag_pointer_index = -1
				_sun_swipe_active = false
				_clear_highlight()


func _process(delta: float) -> void:
	if _is_gameplay_paused():
		return
	if _shake_timer > 0.0:
		_shake_timer = maxf(_shake_timer - delta, 0.0)
		_shake_phase += delta * 54.0
		if _camera != null:
			if _shake_timer > 0.0:
				var falloff: float = _shake_timer / maxf(_shake_duration, 0.01)
				var amp: float = _shake_magnitude * falloff * falloff
				_camera.offset = Vector2(sin(_shake_phase * 1.1) * amp, cos(_shake_phase * 1.7) * amp * 0.72)
			else:
				_shake_magnitude = 0.0
				_camera.offset = Vector2.ZERO
		elif _shake_timer <= 0.0:
			_shake_magnitude = 0.0


func trigger_camera_shake(magnitude_px: float = 9.0, duration_sec: float = 0.22) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_shake_magnitude = maxf(_shake_magnitude, magnitude_px)
	_shake_duration = maxf(duration_sec, 0.08)
	_shake_timer = maxf(_shake_timer, _shake_duration)


func _reset_camera_shake() -> void:
	_shake_timer = 0.0
	_shake_magnitude = 0.0
	if _camera != null:
		_camera.offset = Vector2.ZERO


# ------------------------------------------------------------------------------
# Public Contract for MainController & Tests
# ------------------------------------------------------------------------------

func start_level(level_number: int) -> void:
	_ensure_scene_nodes()
	_init_sim_context()
	_connect_internal_signals()
	_connect_event_bus()

	stop_level()

	var level: LevelData = _reg_get_level(level_number)
	if level == null:
		push_error("LawnController.start_level: unknown level_number %d." % level_number)
		return

	_current_level = level
	_current_level_number = level.level_number
	BlenderAtlasCache.preload_for_level(level, _get_registry())
	_level_active = true
	_level_ended = false
	_schedule_finished = false
	_final_wave_banner_sent = false
	_sim_time = 0.0
	_current_wave_index = 0
	_wave_start_time = 0.0
	_wave_hp_initial = 0.0
	_wave_hp_threshold = 0.5
	_wave_early_triggered = false
	_wave_pending_hp.clear()

	var rows: int = maxi(1, level.lane_count)
	var cols: int = maxi(1, level.col_count)
	var grid_rect: Rect2 = Rect2(
		GRID_ORIGIN,
		Vector2(CELL_SIZE.x * float(cols), CELL_SIZE.y * float(rows))
	)
	_grid.configure(grid_rect, rows, cols)
	_sim.configure(rows, cols)
	_sim.set_x_bounds(BREACH_X_CELL - 0.35, ZOMBIE_SPAWN_X_CELL + 2.0)
	_sim.damage_interceptor = Callable(self, "_on_before_sim_damage")
	_touch_input.grid = _grid

	if _lawn_visuals != null:
		_lawn_visuals.configure_grid(GRID_ORIGIN, CELL_SIZE, rows, cols)
		_lawn_visuals.clear_tile_highlight()

	_sun = clampi(level.starting_sun, 0, MAX_SUN)
	_sky_sun_timer = maxf(1.0, level.sun_drop_interval)
	_plant_food_count = STARTING_PLANT_FOOD
	_plant_food_selected = false
	_plant_food_drag_active = false
	_plant_food_drag_pointer_index = -1
	_wave_plant_food_spawned.clear()

	# Initialize cooldowns for unlocked base plants (ready at start of level).
	_seed_cooldowns.clear()
	_seed_cooldown_totals.clear()
	for plant_id: String in level.unlocked_plants:
		var p_data: PlantData = _reg_get_plant(plant_id)
		var cd: float = p_data.cooldown if p_data != null else 7.5
		_seed_cooldowns[plant_id] = 0.0
		_seed_cooldown_totals[plant_id] = cd
		_reg_mark_entity_discovered("plant", plant_id)
		_emit_bus(&"seed_cooldown_updated", [plant_id, 0.0, cd])

	_spawn_lane_mowers(rows)
	_wave_manager.start(level)

	if _camera != null:
		_camera.position = CAMERA_HOME_POS

	_emit_bus(&"level_loaded", [level.level_number, level.level_id])
	_emit_bus(&"sun_changed", [_sun, _sun])
	_emit_bus(&"plant_food_changed", [_plant_food_count, MAX_PLANT_FOOD])
	_emit_bus(&"wave_progress_changed", [0, level.wave_count, 0.0])

	if _should_play_intro():
		_begin_level_intro(level)
	else:
		_intro_active = false
		_intro_stage = "complete"
		_intro_stage_timer = 0.0
		_intro_plant_banner_timer = 0.0
		_emit_bus(&"level_intro_stage_changed", ["complete"])


func stop_level() -> void:
	var was_in_intro: bool = _intro_active or _intro_stage != "complete" or _intro_plant_banner_timer > 0.0
	_level_active = false
	_level_ended = false
	_schedule_finished = false
	_final_wave_banner_sent = false
	_intro_active = false
	_intro_stage = "complete"
	_intro_stage_timer = 0.0
	_intro_plant_banner_timer = 0.0
	_clear_intro_preview_zombies()
	_reset_camera_shake()
	if _camera != null:
		_camera.position = CAMERA_HOME_POS
	if was_in_intro:
		_emit_bus(&"level_intro_stage_changed", ["complete"])
	_selected_seed_id = ""
	_shovel_active = false
	_drag_active = false
	_drag_plant_id = ""
	_drag_pointer_index = -1
	_plant_food_selected = false
	_plant_food_drag_active = false
	_plant_food_drag_pointer_index = -1
	_sun_swipe_active = false
	_clear_highlight()

	if _wave_manager != null:
		_wave_manager.reset()
	if _touch_input != null:
		_touch_input.cancel_pointer()

	_sim.clear()
	_grid.clear()

	_free_node_dict(_plants_by_id)
	_free_node_dict(_zombies_by_id)
	_free_node_dict(_projectiles_by_id)

	for orb: SunOrb in _sun_orbs:
		if is_instance_valid(orb):
			orb.queue_free()
	_sun_orbs.clear()

	for pf_orb: PlantFoodOrb in _plant_food_orbs:
		if is_instance_valid(pf_orb):
			pf_orb.queue_free()
	_plant_food_orbs.clear()

	for mower: LawnMower in _mowers:
		if is_instance_valid(mower):
			mower.queue_free()
	_mowers.clear()

	for corpse_entry: Dictionary in _dying_corpses:
		var node_raw: Variant = corpse_entry.get("node", null)
		if node_raw is Node and is_instance_valid(node_raw as Node):
			(node_raw as Node).queue_free()
	_dying_corpses.clear()

	_seed_cooldowns.clear()
	_seed_cooldown_totals.clear()
	_wave_pending_hp.clear()
	_wave_plant_food_spawned.clear()


func get_sun() -> int:
	return _sun


func get_current_level_number() -> int:
	return _current_level_number


func get_plant_food() -> int:
	return _plant_food_count


func get_max_plant_food() -> int:
	return MAX_PLANT_FOOD


func add_plant_food(delta: int) -> void:
	if delta == 0:
		return
	var next_val: int = clampi(_plant_food_count + delta, 0, MAX_PLANT_FOOD)
	if next_val != _plant_food_count:
		_plant_food_count = next_val
		_emit_bus(&"plant_food_changed", [_plant_food_count, MAX_PLANT_FOOD])


func set_intro_enabled(enabled: bool, allow_in_headless: bool = false) -> void:
	enable_level_intro = enabled
	_allow_intro_in_headless = allow_in_headless


func skip_level_intro() -> void:
	if not _intro_active and _intro_plant_banner_timer <= 0.0 and _intro_stage == "complete":
		return
	_intro_active = false
	_intro_stage = "complete"
	_intro_stage_timer = 0.0
	_intro_plant_banner_timer = 0.0
	_clear_intro_preview_zombies()
	_reset_camera_shake()
	if _camera != null:
		_camera.position = CAMERA_HOME_POS
	_emit_bus(&"level_intro_stage_changed", ["complete"])


func skip_intro() -> void:
	skip_level_intro()


func is_intro_active() -> bool:
	return _intro_active


func get_intro_stage() -> String:
	return _intro_stage


func prewarm_vfx() -> void:
	_ensure_scene_nodes()
	if _vfx_manager != null:
		_vfx_manager.prewarm_common_presets()


func get_active_plant_food_orbs() -> Array[PlantFoodOrb]:
	var out: Array[PlantFoodOrb] = []
	for orb: PlantFoodOrb in _plant_food_orbs:
		if is_instance_valid(orb) and not orb.is_collected and not orb.is_expired:
			out.append(orb)
	return out


# ------------------------------------------------------------------------------
# Additional Public Inspection & Deterministic Test Helpers
# ------------------------------------------------------------------------------

func set_deterministic_mode(enabled: bool, seed_value: int = 1337) -> void:
	_deterministic_mode = enabled
	if enabled:
		_rng.seed = seed_value


func add_sun(amount: int) -> void:
	if amount == 0:
		return
	var prev: int = _sun
	_sun = clampi(_sun + amount, 0, MAX_SUN)
	var delta: int = _sun - prev
	if delta != 0:
		_emit_bus(&"sun_changed", [_sun, delta])


func get_lawn_grid() -> LawnGrid:
	return _grid


func get_lane_simulator() -> LaneSimulator:
	return _sim


func get_wave_manager() -> WaveManager:
	return _wave_manager


func get_touch_input() -> TouchInputController:
	return _touch_input


func get_current_wave_index() -> int:
	return _current_wave_index


func get_seed_cooldown_remaining(plant_id: String) -> float:
	var raw: Variant = _seed_cooldowns.get(plant_id, 0.0)
	if raw is float:
		return raw
	return 0.0


func get_plant_at(lane: int, col: int) -> PlantEntity:
	var occ: Variant = _grid.get_occupant(Vector2i(col, lane))
	if occ is PlantEntity:
		var p: PlantEntity = occ as PlantEntity
		if is_instance_valid(p) and not p.is_dead:
			return p
	return null


func get_active_zombies() -> Array[ZombieEntity]:
	var out: Array[ZombieEntity] = []
	var vals: Array = _zombies_by_id.values()
	for i: int in range(vals.size()):
		var v: Variant = vals[i]
		if v is ZombieEntity:
			var z: ZombieEntity = v as ZombieEntity
			if is_instance_valid(z) and not z.is_dead:
				out.append(z)
	return out


func get_active_plants() -> Array[PlantEntity]:
	var out: Array[PlantEntity] = []
	var vals: Array = _plants_by_id.values()
	for i: int in range(vals.size()):
		var v: Variant = vals[i]
		if v is PlantEntity:
			var p: PlantEntity = v as PlantEntity
			if is_instance_valid(p) and not p.is_dead:
				out.append(p)
	return out


func get_active_projectiles() -> Array[ProjectileEntity]:
	var out: Array[ProjectileEntity] = []
	var vals: Array = _projectiles_by_id.values()
	for i: int in range(vals.size()):
		var v: Variant = vals[i]
		if v is ProjectileEntity and is_instance_valid(v as ProjectileEntity):
			out.append(v as ProjectileEntity)
	return out


func get_active_sun_orbs() -> Array[SunOrb]:
	var out: Array[SunOrb] = []
	for orb: SunOrb in _sun_orbs:
		if is_instance_valid(orb) and not orb.is_collected and not orb.is_expired:
			out.append(orb)
	return out


func get_lawn_mowers() -> Array[LawnMower]:
	return _mowers


func is_level_ended() -> bool:
	return _level_ended


# ------------------------------------------------------------------------------
# Fixed 60 Hz Simulation Step
# ------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _is_gameplay_paused():
		return
	if not _level_active or _level_ended:
		_tick_dying_corpses(delta)
		_tick_sun_orbs(delta)
		_tick_plant_food_orbs(delta)
		return
	step_simulation(delta)


## Drives the complete simulation deterministically (callable directly by headless tests).
func step_simulation(delta: float) -> void:
	if not _level_active or _level_ended or not is_finite(delta) or delta < 0.0:
		return

	var remaining: float = delta
	while remaining > 1e-6 and _level_active and not _level_ended:
		var dt: float = minf(remaining, LaneSimulator.FIXED_STEP)
		remaining -= dt
		_step_fixed(dt)


func _step_fixed(dt: float) -> void:
	if _intro_active:
		_step_intro(dt)
		return

	if _intro_plant_banner_timer > 0.0:
		_intro_plant_banner_timer -= dt
		if _intro_plant_banner_timer <= 0.0:
			_intro_plant_banner_timer = 0.0
			if _intro_stage != "complete":
				_intro_stage = "complete"
				_emit_bus(&"level_intro_stage_changed", ["complete"])

	_sim_time += dt

	# 1. Seed cooldowns
	_tick_seed_cooldowns(dt)

	# 2. Sky sun timer
	if _current_level != null and _current_level.sun_drop_interval > 0.0:
		_sky_sun_timer -= dt
		if _sky_sun_timer <= 0.0:
			_sky_sun_timer += _current_level.sun_drop_interval
			_spawn_sky_sun()

	# 3. Wave scheduler + PvZ Fusion dynamic early-advance HP check
	_wave_manager.tick(dt)
	if not _level_active or _level_ended:
		return
	_evaluate_dynamic_wave_advance()

	# 4. LaneSimulator swept movement & projectile resolution
	var sim_events: Array[Dictionary] = _sim.advance(dt)
	_process_sim_events(sim_events)
	if not _level_active or _level_ended:
		return

	# 5. Sync visual positions for active zombies and projectiles
	_sync_entity_transforms()

	# 6. Tick modular behaviors for all live plants and zombies (snapshot arrays for safe mutation)
	var plants_snapshot: Array[PlantEntity] = get_active_plants()
	for plant: PlantEntity in plants_snapshot:
		if not _level_active or _level_ended:
			return
		if is_instance_valid(plant) and not plant.is_dead:
			plant.tick_behaviors(dt)

	var zombies_snapshot: Array[ZombieEntity] = get_active_zombies()
	for zombie: ZombieEntity in zombies_snapshot:
		if not _level_active or _level_ended:
			return
		if is_instance_valid(zombie) and not zombie.is_dead:
			zombie.tick_behaviors(dt)

	# 7. Flush any deaths caused synchronously inside behavior ticks
	_sim.flush_dead_entities()
	if not _level_active or _level_ended:
		return

	# 8. Lawnmowers & house breach checks
	_tick_mowers_and_breaches(dt)
	if not _level_active or _level_ended:
		return

	# 9. Sun orbs, Plant Food orbs & fading corpses
	_tick_sun_orbs(dt)
	_tick_plant_food_orbs(dt)
	_tick_dying_corpses(dt)

	# 10. Victory condition: all waves spawned AND all active zombies eliminated
	if _schedule_finished and not _level_ended and _zombies_by_id.is_empty():
		_trigger_level_victory()


# ------------------------------------------------------------------------------
# PvZ2 Level Intro Camera Pan + "READY... SET... PLANT!"
# ------------------------------------------------------------------------------

func _should_play_intro() -> bool:
	if not enable_level_intro:
		return false
	if DisplayServer.get_name() == "headless" and not _allow_intro_in_headless:
		return false
	return true


func _begin_level_intro(level: LevelData) -> void:
	_clear_intro_preview_zombies()
	_intro_active = true
	_intro_stage = "pan_zombies"
	_intro_stage_timer = 0.0
	_intro_plant_banner_timer = 0.0
	if _camera != null:
		_camera.position = CAMERA_HOME_POS
	_spawn_intro_preview_zombies(level)
	_emit_bus(&"level_intro_stage_changed", ["pan_zombies"])


func _get_intro_pan_right_pos() -> Vector2:
	var target_x: float = CAMERA_PAN_RIGHT_POS.x
	if _lawn_visuals != null and is_inside_tree():
		var bounds: Rect2 = _lawn_visuals.get_backdrop_world_bounds()
		var vp_size: Vector2 = get_viewport_rect().size
		if vp_size.is_finite() and vp_size.x > 0.0 and bounds.has_area():
			# Keep the camera inside the clean painted street edge (X <= 2220) so 16:9 reaches 1260 and 19.5:9 never shows seams.
			var painted_right_x: float = minf(bounds.position.x + bounds.size.x, 2220.0)
			var max_cam_x: float = painted_right_x - vp_size.x * 0.5
			target_x = minf(target_x, maxf(CAMERA_HOME_POS.x, max_cam_x))
	return Vector2(target_x, CAMERA_PAN_RIGHT_POS.y)


func _step_intro(dt: float) -> void:
	_intro_stage_timer += dt
	var pan_right_pos: Vector2 = _get_intro_pan_right_pos()
	match _intro_stage:
		"pan_zombies":
			var pan_t: float = clampf(_intro_stage_timer / INTRO_PAN_OUT_SEC, 0.0, 1.0)
			var ease_t: float = pan_t * pan_t * (3.0 - 2.0 * pan_t)
			if _camera != null:
				_camera.position = CAMERA_HOME_POS.lerp(pan_right_pos, ease_t)
			if _intro_stage_timer >= INTRO_PAN_OUT_SEC + INTRO_HOLD_ZOMBIES_SEC:
				_intro_stage = "pan_back"
				_intro_stage_timer = 0.0
				_emit_bus(&"level_intro_stage_changed", ["pan_back"])
		"pan_back":
			var back_t: float = clampf(_intro_stage_timer / INTRO_PAN_BACK_SEC, 0.0, 1.0)
			var ease_b: float = back_t * back_t * (3.0 - 2.0 * back_t)
			if _camera != null:
				_camera.position = pan_right_pos.lerp(CAMERA_HOME_POS, ease_b)
			if _intro_stage_timer >= INTRO_PAN_BACK_SEC:
				if _camera != null:
					_camera.position = CAMERA_HOME_POS
				_intro_stage = "ready"
				_intro_stage_timer = 0.0
				_emit_bus(&"level_intro_stage_changed", ["ready"])
				_emit_bus(&"sfx_requested", ["ready_set"])
		"ready":
			if _intro_stage_timer >= INTRO_READY_SEC:
				_intro_stage = "set"
				_intro_stage_timer = 0.0
				_emit_bus(&"level_intro_stage_changed", ["set"])
				_emit_bus(&"sfx_requested", ["ready_set"])
		"set":
			if _intro_stage_timer >= INTRO_SET_SEC:
				_clear_intro_preview_zombies()
				_intro_active = false
				_intro_stage = "plant"
				_intro_stage_timer = 0.0
				_intro_plant_banner_timer = INTRO_PLANT_BANNER_SEC
				_emit_bus(&"level_intro_stage_changed", ["plant"])
				_emit_bus(&"sfx_requested", ["plant_go"])


func _spawn_intro_preview_zombies(level: LevelData) -> void:
	if _intro_preview_container == null or level == null:
		return
	var pool: Array[String] = []
	for z_id: String in level.allowed_zombies:
		if not z_id.is_empty() and z_id != "flag_zombie":
			pool.append(z_id)
	if pool.is_empty():
		pool.append("normal_zombie")

	var preview_count: int = clampi(maxi(4, pool.size()), 4, 6)
	var x_positions: Array[float] = [1780.0, 1885.0, 1965.0, 2050.0, 1835.0, 2125.0]
	var lane_order: Array[int] = [1, 3, 0, 4, 2, 1]
	for i: int in range(preview_count):
		var z_id: String = pool[i % pool.size()]
		var z_data: ZombieData = _reg_get_zombie(z_id)
		if z_data == null:
			continue
		var rig: ZombieRig = ZombieRig.new()
		rig.name = "IntroPreview_%d" % i
		var lane_idx: int = clampi(lane_order[i % lane_order.size()], 0, _grid.rows - 1)
		var y_world: float = GRID_ORIGIN.y + (float(lane_idx) + 0.5) * CELL_SIZE.y
		rig.position = Vector2(x_positions[i % x_positions.size()], y_world)
		_intro_preview_container.add_child(rig)
		rig.setup(z_data)
		rig.set_walking(false, 0.7)


func _clear_intro_preview_zombies() -> void:
	if _intro_preview_container == null:
		return
	for child: Node in _intro_preview_container.get_children():
		_intro_preview_container.remove_child(child)
		child.queue_free()


# ------------------------------------------------------------------------------
# PvZ2 Plant Food Activation & Super-Abilities
# ------------------------------------------------------------------------------

## Activates Plant Food on the living plant at (lane, col), consuming 1 leaf
## and triggering its PvZ2 super ability (Gatling, Mega-Sun, Iron Armor, Mine Launch, or Mega-Blast).
func try_activate_plant_food(lane: int, col: int) -> Dictionary:
	if _is_gameplay_paused():
		return {"ok": false, "super_type": "", "reason": "paused"}
	if not _level_active or _level_ended or _intro_active:
		return {"ok": false, "super_type": "", "reason": "level_inactive"}
	if _plant_food_count <= 0:
		_emit_bus(&"sfx_requested", ["error"])
		return {"ok": false, "super_type": "", "reason": "no_plant_food"}
	var plant: PlantEntity = get_plant_at(lane, col)
	if plant == null or plant.is_dead or plant.plant_data == null:
		_emit_bus(&"sfx_requested", ["error"])
		return {"ok": false, "super_type": "", "reason": "no_plant"}
	if plant.is_plant_food_barrage_active():
		_emit_bus(&"sfx_requested", ["error"])
		return {"ok": false, "super_type": "", "reason": "super_already_active"}

	var p_data: PlantData = plant.plant_data
	var is_pure_shooter_super: bool = (
		not p_data.has_behavior("instant_explode")
		and not p_data.has_behavior("chomp_devour")
		and not (p_data.has_behavior("armed_landmine") and not p_data.has_behavior("produce_sun"))
		and not (p_data.has_behavior("defensive_wall") and not p_data.has_behavior("produce_sun"))
		and p_data.has_behavior("shoot_projectile")
	)
	var shooter_proj_data: ProjectileData = null
	if is_pure_shooter_super:
		if p_data.projectile_id.is_empty():
			_emit_bus(&"sfx_requested", ["error"])
			return {"ok": false, "super_type": "", "reason": "invalid_projectile"}
		shooter_proj_data = _reg_get_projectile(p_data.projectile_id)
		if shooter_proj_data == null:
			_emit_bus(&"sfx_requested", ["error"])
			return {"ok": false, "super_type": "", "reason": "invalid_projectile"}

	_plant_food_count -= 1
	_emit_bus(&"plant_food_changed", [_plant_food_count, MAX_PLANT_FOOD])
	_emit_bus(&"plant_food_activated", [plant.entity_id, p_data.id, lane, col])
	_emit_bus(&"sfx_requested", ["plant_food"])

	var world_pos: Vector2 = _grid.cell_to_world_center(lane, col)
	plant.play_plant_food_burst()
	if _vfx_manager != null:
		_vfx_manager.spawn_fusion_burst(world_pos, false)

	var super_type: String = ""

	if p_data.has_behavior("instant_explode"):
		super_type = "mega_blast"
		var is_sun_bomb: bool = p_data.has_behavior("sun_on_explode")
		var res: Dictionary = _handle_trigger_explosion(
			plant,
			plant.pos_cell,
			LaneSimulator.Faction.HOSTILE,
			3600.0,
			2.5,
			2,
			true,
			"cherry_explode",
			true,
			is_sun_bomb
		)
		var hit_ids: Array[int] = _extract_int_array(res.get("hit_ids", []))
		var killed_ids: Array[int] = _extract_int_array(res.get("killed_ids", []))
		plant.notify_explosion_resolved(hit_ids, killed_ids)
		if is_sun_bomb:
			_spawn_sun_fountain(world_pos, 4, 25)
		_remove_plant_internal(plant.entity_id, "detonated")

	elif p_data.has_behavior("armed_landmine") and not p_data.has_behavior("produce_sun"):
		super_type = "mine_launch"
		var mine_comp: PlantArmedLandmineBehavior = plant.get_behavior_by_id("armed_landmine") as PlantArmedLandmineBehavior
		if mine_comp != null:
			mine_comp.set_remaining_arm_time(0.0)
		_spawn_random_armed_mines(2)

	elif p_data.has_behavior("chomp_devour"):
		super_type = "chomp_feast"
		var chomp_comp: PlantChompBehavior = plant.get_behavior_by_id("chomp_devour") as PlantChompBehavior
		if chomp_comp != null:
			chomp_comp.reset_for_super()
		_handle_heal_plant(plant.entity_id, plant.max_hp)
		if p_data.has_behavior("defensive_wall"):
			var chomp_armor: float = maxf(plant.iron_armor_hp, IRON_ARMOR_BONUS_HP)
			_sim.set_unit_armor(plant.entity_id, chomp_armor)
			plant.sync_armor(chomp_armor)
			_emit_bus(&"sfx_requested", ["iron_armor"])
		var lane_zombies: Array[Dictionary] = _sim.get_units_in_lane(plant.lane, LaneSimulator.Faction.HOSTILE)
		var ahead_ids: Array[int] = []
		for uz: Dictionary in lane_zombies:
			var pos_raw: Variant = uz.get("position", Vector2.INF)
			var zid_raw: Variant = uz.get("id", -1)
			if pos_raw is Vector2 and zid_raw is int:
				var dx_feast: float = (pos_raw as Vector2).x - plant.pos_cell.x
				if dx_feast >= -0.35 and dx_feast <= 8.5:
					ahead_ids.append(zid_raw)
		ahead_ids.sort_custom(Callable(self, "_sort_feast_zombie_ids"))
		var resolved_feast: int = 0
		for zid_f: int in ahead_ids:
			if resolved_feast >= 3 or plant.is_dead or not is_instance_valid(plant):
				break
			var target_z: ZombieEntity = _get_zombie_by_sim_id(zid_f) as ZombieEntity
			if target_z == null or target_z.is_dead:
				continue
			var is_elite: bool = (target_z.zombie_data != null and target_z.zombie_data.has_tag("elite"))
			if is_elite:
				var dmg_res: Dictionary = _handle_apply_direct_damage(target_z.entity_id, 1800.0, "cherry_explode", plant.entity_id, true, false)
				if dmg_res.get("hit", false) == true:
					resolved_feast += 1
			elif _handle_devour_zombie(target_z.entity_id, plant.entity_id):
				resolved_feast += 1
		if not plant.is_dead and is_instance_valid(plant):
			if p_data.has_behavior("produce_sun") or p_data.id == "sun_chomper":
				_spawn_sun_fountain(world_pos, 4, 25)
				_emit_bus(&"sfx_requested", ["sun_spawn"])
			plant.play_chomp_bite()
			_emit_bus(&"sfx_requested", ["bite"])

	elif p_data.has_behavior("defensive_wall"):
		super_type = "iron_armor"
		_handle_heal_plant(plant.entity_id, plant.max_hp)
		var target_armor: float = maxf(plant.iron_armor_hp, IRON_ARMOR_BONUS_HP)
		_sim.set_unit_armor(plant.entity_id, target_armor)
		plant.sync_armor(target_armor)
		_emit_bus(&"sfx_requested", ["iron_armor"])
		if p_data.has_behavior("produce_sun"):
			var sun_orbs: int = 6 if p_data.tier >= 2 else 4
			_spawn_sun_fountain(world_pos, sun_orbs, 25)
			_emit_bus(&"sfx_requested", ["sun_spawn"])
		if p_data.has_behavior("shoot_projectile") and not p_data.projectile_id.is_empty():
			var wall_proj: ProjectileData = _reg_get_projectile(p_data.projectile_id)
			if wall_proj != null:
				var wall_shots: int = 8 if wall_proj.splash_radius_cells > 0.0 else 12
				var sec_id: String = str(p_data.get_behavior_param("shoot_projectile", "secondary_projectile_id", ""))
				var sec_ch: float = _dict_float(p_data.get_behavior_param("shoot_projectile", "secondary_chance", 0.0), 0.0)
				plant.start_plant_food_barrage(p_data.projectile_id, wall_shots, 1.2, sec_id, sec_ch)
				_emit_bus(&"sfx_requested", ["gatling_pea"])

	elif is_pure_shooter_super:
		super_type = "gatling"
		var sec_id: String = str(p_data.get_behavior_param("shoot_projectile", "secondary_projectile_id", ""))
		var sec_ch: float = _dict_float(p_data.get_behavior_param("shoot_projectile", "secondary_chance", 0.0), 0.0)
		var shot_count: int = 30
		if shooter_proj_data != null and shooter_proj_data.has_behavior("explode_on_hit"):
			shot_count = 12
		elif not sec_id.is_empty() and sec_ch > 0.0:
			shot_count = 20
		plant.start_plant_food_barrage(p_data.projectile_id, shot_count, 1.4, sec_id, sec_ch)
		_emit_bus(&"sfx_requested", ["gatling_pea"])
		if p_data.has_behavior("produce_sun"):
			_spawn_sun_fountain(world_pos, 2, 25)

	elif p_data.has_behavior("produce_sun"):
		super_type = "mega_sun"
		_spawn_sun_fountain(world_pos, 6, 25)
		_emit_bus(&"sfx_requested", ["sun_spawn"])

	else:
		super_type = "full_heal"
		_handle_heal_plant(plant.entity_id, plant.max_hp)

	return {"ok": true, "super_type": super_type, "plant_id": p_data.id, "reason": ""}


func _sort_feast_zombie_ids(a: int, b: int) -> bool:
	var za: ZombieEntity = _get_zombie_by_sim_id(a) as ZombieEntity
	var zb: ZombieEntity = _get_zombie_by_sim_id(b) as ZombieEntity
	var xa: float = za.pos_cell.x if za != null else 99.0
	var xb: float = zb.pos_cell.x if zb != null else 99.0
	if is_equal_approx(xa, xb):
		return a < b
	return xa < xb


func _spawn_sun_fountain(origin_world: Vector2, orb_count: int, amount_per_orb: int) -> void:
	for i: int in range(orb_count):
		var angle: float = TAU * float(i) / float(maxi(1, orb_count))
		var spread: Vector2 = Vector2(cos(angle) * 64.0, sin(angle) * 44.0 - 18.0)
		var target_pos: Vector2 = Vector2(
			clampf(origin_world.x + spread.x, GRID_ORIGIN.x + 28.0, GRID_ORIGIN.x + CELL_SIZE.x * float(_grid.columns) - 28.0),
			clampf(origin_world.y + spread.y, GRID_ORIGIN.y + 38.0, GRID_ORIGIN.y + CELL_SIZE.y * float(_grid.rows) - 28.0)
		)
		var orb: SunOrb = SunOrb.new()
		orb.setup(amount_per_orb, origin_world + Vector2(0.0, -24.0), target_pos, false)
		orb.arrived_at_hud.connect(_on_sun_orb_arrived)
		_sun_orbs_container.add_child(orb)
		_sun_orbs.append(orb)


func _spawn_random_armed_mines(count: int) -> int:
	var empty_cells: Array[Vector2i] = []
	for r: int in range(_grid.rows):
		for c: int in range(_grid.columns):
			if get_plant_at(r, c) == null:
				empty_cells.append(Vector2i(c, r))
	if empty_cells.is_empty():
		return 0
	# Deterministic Fisher-Yates shuffle using _rng.
	for i: int in range(empty_cells.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: Vector2i = empty_cells[i]
		empty_cells[i] = empty_cells[j]
		empty_cells[j] = tmp
	var spawned: int = 0
	var limit: int = mini(count, empty_cells.size())
	for i: int in range(limit):
		var cell: Vector2i = empty_cells[i]
		var node: Node = _handle_spawn_free_plant("potato_mine", cell.y, cell.x, 0.0)
		if node != null:
			spawned += 1
	return spawned


# ------------------------------------------------------------------------------
# Placement, Fusion Engine & Shovel
# ------------------------------------------------------------------------------

## Evaluates whether planting plant_id at (lane, col) is "valid", "fusion", or "invalid".
func evaluate_cell_placement(lane: int, col: int, plant_id: String) -> Dictionary:
	if not _grid.is_in_bounds(lane, col):
		return {"state": "invalid", "recipe": null, "result_plant_id": "", "reason": "out_of_bounds"}
	if _current_level != null and not _current_level.unlocked_plants.has(plant_id):
		return {"state": "invalid", "recipe": null, "result_plant_id": "", "reason": "plant_locked"}
	var catalyst_data: PlantData = _reg_get_plant(plant_id)
	if catalyst_data == null:
		return {"state": "invalid", "recipe": null, "result_plant_id": "", "reason": "unknown_plant"}
	if _sun < catalyst_data.sun_cost:
		return {"state": "invalid", "recipe": null, "result_plant_id": "", "reason": "insufficient_sun"}
	if get_seed_cooldown_remaining(plant_id) > 0.0:
		return {"state": "invalid", "recipe": null, "result_plant_id": "", "reason": "on_cooldown"}

	var existing: PlantEntity = get_plant_at(lane, col)
	if existing == null:
		return {"state": "valid", "recipe": null, "result_plant_id": plant_id, "reason": ""}

	if existing.plant_data == null:
		return {"state": "invalid", "recipe": null, "result_plant_id": "", "reason": "occupied"}

	var recipe: FusionRecipe = _reg_find_fusion(existing.plant_data.id, plant_id)
	if recipe != null:
		if _current_level != null and recipe.unlock_level > _current_level.level_number:
			return {"state": "invalid", "recipe": null, "result_plant_id": "", "reason": "recipe_locked"}
		if _reg_get_plant(recipe.result_plant_id) == null:
			return {"state": "invalid", "recipe": null, "result_plant_id": "", "reason": "missing_result_plant"}
		return {
			"state": "fusion",
			"recipe": recipe,
			"result_plant_id": recipe.result_plant_id,
			"reason": "",
		}
	return {"state": "invalid", "recipe": null, "result_plant_id": "", "reason": "no_recipe"}


## Attempts to plant or fuse plant_id at (lane, col). Atomically validates & spawns
## before spending sun or starting cooldown, executing directional on_fuse_event & HP inheritance.
func try_place_or_fuse(lane: int, col: int, plant_id: String) -> Dictionary:
	if not _level_active or _level_ended:
		return {"ok": false, "action": "none", "entity": null, "reason": "level_inactive"}

	var eval: Dictionary = evaluate_cell_placement(lane, col, plant_id)
	var state: String = str(eval.get("state", "invalid"))
	var reason: String = str(eval.get("reason", ""))
	if state == "invalid":
		var existing_reject: PlantEntity = get_plant_at(lane, col)
		if existing_reject != null and existing_reject.plant_data != null:
			_emit_bus(&"fusion_rejected", [lane, col, existing_reject.plant_data.id, plant_id, reason])
		_emit_bus(&"sfx_requested", ["error"])
		return {"ok": false, "action": "rejected", "entity": null, "reason": reason}

	var catalyst_data: PlantData = _reg_get_plant(plant_id)
	if catalyst_data == null:
		return {"ok": false, "action": "rejected", "entity": null, "reason": "unknown_plant"}

	if state == "valid":
		var placed: PlantEntity = _spawn_plant_entity(catalyst_data, lane, col, catalyst_data.max_hp, -1.0)
		if placed == null:
			_emit_bus(&"sfx_requested", ["error"])
			return {"ok": false, "action": "rejected", "entity": null, "reason": "spawn_failed"}
		_commit_seed_cost_and_cooldown(catalyst_data)
		placed.play_plant_pop()
		_reg_mark_entity_discovered("plant", catalyst_data.id)
		_emit_bus(&"plant_placed", [placed.entity_id, catalyst_data.id, lane, col])
		_emit_bus(&"sfx_requested", ["plant"])
		return {"ok": true, "action": "planted", "entity": placed, "reason": ""}

	# Fusion path: pre-validate every dependency BEFORE mutating sun, cooldown, or board!
	var recipe_raw: Variant = eval.get("recipe", null)
	var recipe: FusionRecipe = recipe_raw as FusionRecipe
	var existing: PlantEntity = get_plant_at(lane, col)
	if recipe == null or existing == null or existing.plant_data == null or existing.is_dead:
		return {"ok": false, "action": "rejected", "entity": null, "reason": "missing_fusion_state"}

	var result_data: PlantData = _reg_get_plant(recipe.result_plant_id)
	if result_data == null:
		return {"ok": false, "action": "rejected", "entity": null, "reason": "missing_result_plant"}

	var base_data: PlantData = existing.plant_data
	var base_id: String = base_data.id
	var base_hp: float = existing.current_hp
	var base_max_hp: float = existing.max_hp
	var base_had_landmine: bool = base_data.has_behavior("armed_landmine")
	var base_arm_remaining: float = -1.0
	if base_had_landmine:
		var mine_comp: PlantArmedLandmineBehavior = existing.get_behavior_by_id("armed_landmine") as PlantArmedLandmineBehavior
		if mine_comp != null:
			base_arm_remaining = mine_comp.get_remaining_arm_time()

	var inherited_hp: float = _reg_compute_inherited_hp(
		recipe, base_hp, base_max_hp, result_data.max_hp, catalyst_data.max_hp
	)

	# Remove existing base plant with reason="fused" (NEVER fires death blasts/death sun!).
	_remove_plant_internal(existing.entity_id, "fused")

	var override_arm: float = -1.0
	if recipe.on_fuse_event == "preserve_arm_timer" and base_had_landmine and result_data.has_behavior("armed_landmine"):
		override_arm = maxf(0.5, base_arm_remaining)

	var fused: PlantEntity = _spawn_plant_entity(result_data, lane, col, inherited_hp, override_arm)
	if fused == null:
		# Roll back base plant cleanly if spawning the hybrid somehow failed.
		_spawn_plant_entity(base_data, lane, col, base_hp, base_arm_remaining if base_had_landmine else -1.0)
		_emit_bus(&"sfx_requested", ["error"])
		return {"ok": false, "action": "rejected", "entity": null, "reason": "spawn_failed"}

	_commit_seed_cost_and_cooldown(catalyst_data)
	fused.play_fusion_birth()
	var world_pos: Vector2 = _grid.cell_to_world_center(lane, col)

	# Directional on_fuse_event: cherry_explode_1800 fires ONLY when cherry_bomb is placed catalyst
	# and is explicitly skipped for sun_bomb.
	var triggered_cherry_fuse_blast: bool = (
		recipe.on_fuse_event == "cherry_explode_1800"
		and plant_id == "cherry_bomb"
		and result_data.id != "sun_bomb"
	)
	if triggered_cherry_fuse_blast:
		_handle_trigger_explosion(
			fused,
			fused.pos_cell,
			LaneSimulator.Faction.HOSTILE,
			1800.0,
			1.5,
			1,
			true,
			"cherry_explode",
			true,
			false
		)

	_reg_mark_fusion_discovered(recipe.id)
	_reg_mark_entity_discovered("plant", result_data.id)
	_emit_bus(&"plant_fused", [
		fused.entity_id,
		recipe.id,
		base_id,
		plant_id,
		result_data.id,
		lane,
		col,
	])
	if _vfx_manager != null:
		_vfx_manager.spawn_fusion_burst(world_pos, triggered_cherry_fuse_blast)
		if not recipe.vfx_scene.is_empty():
			_vfx_manager.spawn_vfx(recipe.vfx_scene, world_pos)
	if triggered_cherry_fuse_blast:
		trigger_camera_shake(10.0, 0.24)
	else:
		trigger_camera_shake(4.5, 0.14)
	_emit_bus(&"sfx_requested", ["fusion"])

	return {
		"ok": true,
		"action": "fused",
		"entity": fused,
		"recipe_id": recipe.id,
		"cherry_blast_triggered": triggered_cherry_fuse_blast,
		"reason": "",
	}


func _commit_seed_cost_and_cooldown(catalyst_data: PlantData) -> void:
	if catalyst_data.sun_cost > 0:
		_sun = maxi(0, _sun - catalyst_data.sun_cost)
		_emit_bus(&"sun_spent", [catalyst_data.sun_cost, catalyst_data.id])
		_emit_bus(&"sun_changed", [_sun, -catalyst_data.sun_cost])
	if catalyst_data.cooldown > 0.0:
		_seed_cooldowns[catalyst_data.id] = catalyst_data.cooldown
		_seed_cooldown_totals[catalyst_data.id] = catalyst_data.cooldown
		_emit_bus(&"seed_cooldown_updated", [catalyst_data.id, catalyst_data.cooldown, catalyst_data.cooldown])


## Removes a plant at (lane, col) using the shovel without triggering combat death behaviors.
func try_shovel(lane: int, col: int) -> bool:
	if not _level_active or _level_ended:
		return false
	var existing: PlantEntity = get_plant_at(lane, col)
	if existing == null:
		return false
	_remove_plant_internal(existing.entity_id, "shoveled")
	_emit_bus(&"sfx_requested", ["shovel"])
	return true


# ------------------------------------------------------------------------------
# Entity Spawning & Removal Internals
# ------------------------------------------------------------------------------

func _spawn_plant_entity(
	plant_data: PlantData,
	lane: int,
	col: int,
	initial_hp: float,
	override_arm_time: float
) -> PlantEntity:
	if not _grid.is_in_bounds(lane, col) or get_plant_at(lane, col) != null:
		return null
	var pos_cell: Vector2 = Vector2(float(col) + 0.5, float(lane))
	var safe_hp: float = clampf(initial_hp, 1.0, maxf(1.0, plant_data.max_hp))
	var sim_id: int = _sim.add_unit(LaneSimulator.Faction.ALLY, pos_cell, safe_hp, 0.0, 0.0, 0.28, 0.0)
	if sim_id < 0:
		return null

	var world_pos: Vector2 = _grid.cell_to_world_center(lane, col)
	var plant: PlantEntity = PlantEntity.new()
	plant.setup(sim_id, plant_data, lane, col, pos_cell, safe_hp, world_pos, _sim_ctx)
	if not _grid.occupy(Vector2i(col, lane), plant):
		_sim.remove_unit(sim_id)
		plant.queue_free()
		return null
	_plants_container.add_child(plant)
	_plants_by_id[sim_id] = plant
	plant.run_on_spawn()

	if override_arm_time >= 0.0:
		var mine_comp: PlantArmedLandmineBehavior = plant.get_behavior_by_id("armed_landmine") as PlantArmedLandmineBehavior
		if mine_comp != null:
			mine_comp.set_remaining_arm_time(override_arm_time)

	return plant


func _remove_plant_internal(plant_sim_id: int, reason: String) -> void:
	var plant_raw: Variant = _plants_by_id.get(plant_sim_id, null)
	if not (plant_raw is PlantEntity):
		return
	var plant: PlantEntity = plant_raw as PlantEntity
	if plant.is_dead:
		return

	# Synchronous dead guard before any death behaviors run!
	plant.is_dead = true
	plant.cancel_plant_food_barrage()
	_plants_by_id.erase(plant_sim_id)
	var cell: Vector2i = Vector2i(plant.col, plant.lane)
	if is_same(_grid.get_occupant(cell), plant):
		_grid.remove(cell)
	_sim.remove_unit(plant_sim_id)

	var p_id: String = plant.plant_data.id if plant.plant_data != null else ""
	if reason == "killed" or reason == "detonated":
		plant.notify_death(reason)
		_emit_bus(&"plant_died", [plant_sim_id, p_id, plant.lane, plant.col])

	_emit_bus(&"plant_removed", [plant_sim_id, p_id, plant.lane, plant.col, reason])
	if is_instance_valid(plant):
		plant.queue_free()


## Directly spawns a zombie at (lane, x_cell) — also used by WaveManager and tests.
func spawn_zombie_direct(
	zombie_id: String,
	lane: int,
	x_cell: float = ZOMBIE_SPAWN_X_CELL,
	wave_index: int = 1,
	with_plant_food: bool = false
) -> ZombieEntity:
	var z_data: ZombieData = _reg_get_zombie(zombie_id)
	if z_data == null or _current_level == null:
		return null
	var clamped_lane: int = clampi(lane, 0, _grid.rows - 1)
	var speed_scale: float = 1.0
	if not _deterministic_mode and zombie_id != "flag_zombie":
		speed_scale = _rng.randf_range(1.0, 1.32)

	var move_speed: float = z_data.move_speed * speed_scale
	var pos_cell: Vector2 = Vector2(x_cell, float(clamped_lane))
	# contact_dps = 0.0 because ZombieEatPlantBehavior drives authoritative discrete bite offsets.
	var sim_id: int = _sim.add_unit(
		LaneSimulator.Faction.HOSTILE,
		pos_cell,
		z_data.max_hp,
		z_data.armor_hp,
		-move_speed,
		0.26,
		0.0
	)
	if sim_id < 0:
		return null
	if z_data.second_armor_hp > 0.0:
		_sim.set_unit_second_armor(sim_id, z_data.second_armor_hp)

	var world_pos: Vector2 = _grid.continuous_cell_to_world(pos_cell)
	var zombie: ZombieEntity = ZombieEntity.new()
	zombie.setup(sim_id, z_data, wave_index, clamped_lane, pos_cell, world_pos, speed_scale, _sim_ctx)
	_zombies_container.add_child(zombie)
	_zombies_by_id[sim_id] = zombie
	zombie.run_on_spawn()
	if with_plant_food:
		zombie.set_has_plant_food(true)

	_reg_mark_entity_discovered("zombie", z_data.id)
	_emit_bus(&"zombie_spawned", [sim_id, z_data.id, clamped_lane])
	return zombie


func _handle_zombie_killed(zombie: ZombieEntity, is_ash: bool) -> void:
	if zombie == null or zombie.is_dead:
		return
	zombie.is_dead = true
	_zombies_by_id.erase(zombie.entity_id)
	var z_id: String = zombie.zombie_data.id if zombie.zombie_data != null else ""
	var world_pos: Vector2 = zombie.position
	var dropped_pf: bool = zombie.has_plant_food
	zombie.notify_death("killed", is_ash)
	_emit_bus(&"zombie_died", [zombie.entity_id, z_id, zombie.lane, world_pos])
	_emit_bus(&"sfx_requested", ["zombie_die"])
	if dropped_pf:
		_spawn_plant_food_orb(world_pos)
	_dying_corpses.append({"node": zombie, "timer": CORPSE_CLEANUP_SEC})


# ------------------------------------------------------------------------------
# SimContext Callbacks (Bridging Behaviors <-> LaneSimulator & Visuals)
# ------------------------------------------------------------------------------

func _init_sim_context() -> void:
	_sim_ctx.simulator = _sim
	_sim_ctx.grid = _grid
	_sim_ctx.spawn_projectile_cb = Callable(self, "_handle_spawn_projectile")
	_sim_ctx.spawn_sun_cb = Callable(self, "_handle_spawn_sun")
	_sim_ctx.trigger_explosion_cb = Callable(self, "_handle_trigger_explosion")
	_sim_ctx.apply_direct_damage_cb = Callable(self, "_handle_apply_direct_damage")
	_sim_ctx.heal_plant_cb = Callable(self, "_handle_heal_plant")
	_sim_ctx.remove_plant_cb = Callable(self, "_remove_plant_internal")
	_sim_ctx.spawn_free_plant_cb = Callable(self, "_handle_spawn_free_plant")
	_sim_ctx.spawn_zombie_at_cb = Callable(self, "_handle_spawn_zombie_at")
	_sim_ctx.get_plant_by_sim_id_cb = Callable(self, "_get_plant_by_sim_id")
	_sim_ctx.get_zombie_by_sim_id_cb = Callable(self, "_get_zombie_by_sim_id")
	_sim_ctx.request_sfx_cb = Callable(self, "_handle_request_sfx")
	_sim_ctx.spawn_vfx_cb = Callable(self, "_handle_spawn_vfx")
	_sim_ctx.cell_to_world_cb = Callable(self, "_cell_to_world_continuous")
	_sim_ctx.apply_slow_to_zombie_cb = Callable(self, "_handle_apply_slow_to_zombie")
	_sim_ctx.get_projectile_data_cb = Callable(self, "_reg_get_projectile")
	_sim_ctx.randf_cb = Callable(self, "_handle_randf_unit")
	_sim_ctx.devour_zombie_cb = Callable(self, "_handle_devour_zombie")


func _handle_randf_unit() -> float:
	return _rng.randf()


func _handle_devour_zombie(zombie_sim_id: int, _source_plant_sim_id: int) -> bool:
	var zombie: ZombieEntity = _get_zombie_by_sim_id(zombie_sim_id) as ZombieEntity
	if zombie == null or zombie.is_dead:
		return false
	zombie.is_dead = true
	_zombies_by_id.erase(zombie_sim_id)
	_sim.remove_unit(zombie_sim_id)
	var z_id: String = zombie.zombie_data.id if zombie.zombie_data != null else ""
	var world_pos: Vector2 = zombie.position
	var dropped_pf: bool = zombie.has_plant_food
	# Pass reason="devoured" so killed-only death summons/explosions are authentically bypassed!
	zombie.notify_death("devoured", false)
	_emit_bus(&"zombie_died", [zombie_sim_id, z_id, zombie.lane, world_pos])
	if dropped_pf:
		_spawn_plant_food_orb(world_pos)
	if is_instance_valid(zombie):
		zombie.queue_free()
	return true


func _handle_spawn_projectile(
	faction: int,
	projectile_id: String,
	pos_cell: Vector2,
	vel_cell: Vector2,
	damage_override: float,
	source_unit_id: int
) -> int:
	var p_data: ProjectileData = _reg_get_projectile(projectile_id)
	if p_data == null:
		return -1

	var dmg: float = damage_override if damage_override >= 0.0 else p_data.damage
	var explode_on_hit: bool = p_data.has_behavior("explode_on_hit")
	var exp_radius: float = 0.0
	var exp_dmg: float = dmg
	var exp_span: int = 1
	var dmg_type: String = "normal"
	if explode_on_hit:
		exp_radius = _dict_float(p_data.get_behavior_param("explode_on_hit", "radius_cells", 1.0), 1.0)
		exp_dmg = _dict_float(p_data.get_behavior_param("explode_on_hit", "explosion_damage", dmg), dmg)
		exp_span = _dict_int(p_data.get_behavior_param("explode_on_hit", "lane_span", 1), 1)
		if projectile_id.contains("cherry"):
			dmg_type = "cherry_explode"
		else:
			dmg_type = "explode"
	elif faction == LaneSimulator.Faction.HOSTILE:
		dmg_type = "zombie_pea"

	var sim_id: int = _sim.add_projectile_ex(
		faction,
		pos_cell,
		vel_cell,
		dmg,
		p_data.max_hits,
		0.0 if explode_on_hit else p_data.splash_radius_cells,
		0.0 if explode_on_hit else p_data.splash_damage_ratio,
		explode_on_hit,
		exp_radius,
		exp_dmg,
		exp_span,
		dmg_type,
		source_unit_id,
		projectile_id
	)
	if sim_id < 0:
		return -1

	var y_off: float = -24.0
	if projectile_id == "rolling_nut" or projectile_id == "rolling_cherry_nut":
		y_off = 12.0
	elif faction == LaneSimulator.Faction.HOSTILE:
		y_off = -34.0
	elif source_unit_id > 0:
		var src_plant: PlantEntity = _get_plant_by_sim_id(source_unit_id) as PlantEntity
		if src_plant != null and src_plant.rig != null and src_plant.rig.muzzle_marker != null:
			y_off = src_plant.rig.muzzle_marker.position.y

	var world_pos: Vector2 = _grid.continuous_cell_to_world(pos_cell)
	var proj_node: ProjectileEntity = ProjectileEntity.new()
	proj_node.setup(sim_id, p_data, faction, source_unit_id, vel_cell, world_pos, y_off)
	_projectiles_container.add_child(proj_node)
	_projectiles_by_id[sim_id] = proj_node
	return sim_id


func _handle_spawn_sun(amount: int, world_pos: Vector2, from_sky: bool) -> void:
	if amount <= 0:
		return
	var target_pos: Vector2 = world_pos
	if not from_sky:
		var dx: float = _rng.randf_range(-42.0, 42.0) if not _deterministic_mode else 24.0
		var dy: float = _rng.randf_range(16.0, 42.0) if not _deterministic_mode else 28.0
		target_pos = Vector2(
			clampf(world_pos.x + dx, GRID_ORIGIN.x + 24.0, GRID_ORIGIN.x + CELL_SIZE.x * float(_grid.columns) - 24.0),
			clampf(world_pos.y + dy, GRID_ORIGIN.y + 36.0, GRID_ORIGIN.y + CELL_SIZE.y * float(_grid.rows) - 24.0)
		)
	var orb: SunOrb = SunOrb.new()
	orb.setup(amount, world_pos, target_pos, from_sky)
	orb.arrived_at_hud.connect(_on_sun_orb_arrived)
	_sun_orbs_container.add_child(orb)
	_sun_orbs.append(orb)


func _spawn_sky_sun() -> void:
	var min_x: float = GRID_ORIGIN.x + 60.0
	var max_x: float = GRID_ORIGIN.x + CELL_SIZE.x * float(_grid.columns) - 60.0
	var min_y: float = GRID_ORIGIN.y + 80.0
	var max_y: float = GRID_ORIGIN.y + CELL_SIZE.y * float(_grid.rows) - 70.0
	var sx: float = _rng.randf_range(min_x, max_x) if not _deterministic_mode else (min_x + max_x) * 0.5
	var ty: float = _rng.randf_range(min_y, max_y) if not _deterministic_mode else (min_y + max_y) * 0.5
	var orb: SunOrb = SunOrb.new()
	orb.setup(SKY_SUN_AMOUNT, Vector2(sx, 72.0), Vector2(sx, ty), true)
	orb.arrived_at_hud.connect(_on_sun_orb_arrived)
	_sun_orbs_container.add_child(orb)
	_sun_orbs.append(orb)


func _spawn_plant_food_orb(world_pos: Vector2) -> void:
	var clamped_target: Vector2 = Vector2(
		clampf(world_pos.x, GRID_ORIGIN.x + 48.0, GRID_ORIGIN.x + CELL_SIZE.x * float(_grid.columns) - 48.0),
		clampf(world_pos.y + 18.0, GRID_ORIGIN.y + 48.0, GRID_ORIGIN.y + CELL_SIZE.y * float(_grid.rows) - 36.0)
	)
	var pf_orb: PlantFoodOrb = PlantFoodOrb.new()
	pf_orb.setup(world_pos + Vector2(0.0, -28.0), clamped_target)
	pf_orb.auto_collect_due.connect(_on_plant_food_orb_auto_collect)
	pf_orb.arrived_at_hud.connect(_on_plant_food_orb_arrived)
	_sun_orbs_container.add_child(pf_orb)
	_plant_food_orbs.append(pf_orb)
	_emit_bus(&"sfx_requested", ["plant_food_drop"])


func _handle_trigger_explosion(
	source_node: Node,
	center_cell: Vector2,
	target_faction: int,
	damage: float,
	radius_cells: float,
	lane_span: int,
	is_box_chebyshev: bool,
	damage_type: String,
	is_ash: bool,
	is_sun_bomb: bool
) -> Dictionary:
	var source_id: int = -1
	if source_node is PlantEntity:
		source_id = (source_node as PlantEntity).entity_id
	elif source_node is ZombieEntity:
		source_id = (source_node as ZombieEntity).entity_id

	var result: Dictionary = _sim.trigger_aoe_explosion(
		center_cell,
		target_faction,
		damage,
		radius_cells,
		lane_span,
		is_box_chebyshev,
		damage_type,
		source_id,
		is_ash
	)

	var hit_ids_raw: Variant = result.get("hit_ids", [])
	var killed_ids_raw: Variant = result.get("killed_ids", [])
	var killed_set: Dictionary = {}
	if killed_ids_raw is Array:
		var k_arr: Array = killed_ids_raw
		for i: int in range(k_arr.size()):
			var kid: Variant = k_arr[i]
			if kid is int:
				killed_set[kid] = true

	if hit_ids_raw is Array:
		var h_arr: Array = hit_ids_raw
		for i: int in range(h_arr.size()):
			var hid: Variant = h_arr[i]
			if not (hid is int):
				continue
			var uid: int = hid
			if target_faction == LaneSimulator.Faction.HOSTILE:
				var z: ZombieEntity = _get_zombie_by_sim_id(uid) as ZombieEntity
				if z != null and not z.is_dead:
					var snap: Dictionary = _sim.get_unit(uid)
					var new_hp: float = _dict_float(snap.get("hp", 0.0), 0.0)
					var new_armor: float = _dict_float(snap.get("armor", 0.0), 0.0)
					var new_second: float = _sim.get_unit_second_armor(uid)
					z.sync_damage_state(new_hp, new_armor, new_second, damage, damage_type)
					_emit_bus(&"zombie_damaged", [uid, z.lane, z.current_hp, z.max_hp, z.armor_hp])
					if killed_set.has(uid) or not _sim.is_unit_alive(uid):
						_handle_zombie_killed(z, is_ash)
			else:
				var p: PlantEntity = _get_plant_by_sim_id(uid) as PlantEntity
				if p != null and not p.is_dead:
					var snap_p: Dictionary = _sim.get_unit(uid)
					var p_hp: float = _dict_float(snap_p.get("hp", 0.0), 0.0)
					var p_armor: float = _dict_float(snap_p.get("armor", 0.0), 0.0)
					p.sync_armor(p_armor)
					p.sync_hp(p_hp)
					p.notify_damaged(damage, damage_type)
					_emit_bus(&"plant_damaged", [uid, p.lane, p.col, p.current_hp, p.max_hp])
					if killed_set.has(uid) or not _sim.is_unit_alive(uid):
						_remove_plant_internal(uid, "killed")

	var world_pos: Vector2 = _grid.continuous_cell_to_world(center_cell)
	if _vfx_manager != null:
		_vfx_manager.spawn_explosion(world_pos, radius_cells * CELL_SIZE.x, is_sun_bomb)
	trigger_camera_shake(11.0 if radius_cells >= 1.5 else 7.5, 0.24)
	_emit_bus(&"sfx_requested", ["explosion"])
	return result


func _handle_apply_direct_damage(
	target_sim_id: int,
	amount: float,
	damage_type: String,
	source_sim_id: int,
	bypass_second_armor: bool,
	is_ash: bool
) -> Dictionary:
	var res: Dictionary = _sim.apply_damage(
		target_sim_id, amount, damage_type, source_sim_id, bypass_second_armor, is_ash
	)
	if res.get("hit", false) != true:
		return res

	var amount_dealt: float = _dict_float(res.get("amount_dealt", amount), amount)
	var killed: bool = (res.get("killed", false) == true) or not _sim.is_unit_alive(target_sim_id)
	var live_snap: Dictionary = _sim.get_unit(target_sim_id)
	var new_hp: float = 0.0 if killed else _dict_float(live_snap.get("hp", 0.0), 0.0)
	var new_armor: float = 0.0 if killed else _dict_float(live_snap.get("armor", 0.0), 0.0)
	var new_second: float = 0.0 if killed else _sim.get_unit_second_armor(target_sim_id)

	var plant: PlantEntity = _get_plant_by_sim_id(target_sim_id) as PlantEntity
	if plant != null and not plant.is_dead:
		plant.sync_armor(new_armor)
		plant.sync_hp(new_hp)
		plant.notify_damaged(amount_dealt, damage_type)
		_emit_bus(&"plant_damaged", [plant.entity_id, plant.lane, plant.col, plant.current_hp, plant.max_hp])
		if killed:
			_remove_plant_internal(plant.entity_id, "killed")
		return res

	var zombie: ZombieEntity = _get_zombie_by_sim_id(target_sim_id) as ZombieEntity
	if zombie != null and not zombie.is_dead:
		zombie.sync_damage_state(new_hp, new_armor, new_second, amount_dealt, damage_type)
		_emit_bus(&"zombie_damaged", [zombie.entity_id, zombie.lane, zombie.current_hp, zombie.max_hp, zombie.armor_hp])
		if killed:
			_handle_zombie_killed(zombie, is_ash)

	return res


func _handle_heal_plant(plant_sim_id: int, amount: float) -> float:
	var plant: PlantEntity = _get_plant_by_sim_id(plant_sim_id) as PlantEntity
	if plant == null or plant.is_dead:
		return 0.0
	var healed: float = _sim.heal_unit(plant_sim_id, amount, plant.max_hp)
	if healed > 0.0:
		var snap: Dictionary = _sim.get_unit(plant_sim_id)
		plant.sync_hp(_dict_float(snap.get("hp", plant.current_hp + healed), plant.current_hp + healed))
	return healed


func _handle_spawn_free_plant(plant_id: String, lane: int, col: int, override_arm_time: float) -> Node:
	if not _grid.is_in_bounds(lane, col) or get_plant_at(lane, col) != null:
		return null
	var p_data: PlantData = _reg_get_plant(plant_id)
	if p_data == null:
		return null
	var spawned: PlantEntity = _spawn_plant_entity(p_data, lane, col, p_data.max_hp, override_arm_time)
	if spawned != null:
		spawned.play_plant_pop()
		_emit_bus(&"plant_placed", [spawned.entity_id, p_data.id, lane, col])
	return spawned


func _handle_spawn_zombie_at(zombie_id: String, lane: int, x_cell: float, wave_index: int) -> Node:
	return spawn_zombie_direct(zombie_id, lane, x_cell, wave_index)


func _get_plant_by_sim_id(sim_id: int) -> Node:
	var raw: Variant = _plants_by_id.get(sim_id, null)
	if raw is PlantEntity:
		return raw as PlantEntity
	return null


func _get_zombie_by_sim_id(sim_id: int) -> Node:
	var raw: Variant = _zombies_by_id.get(sim_id, null)
	if raw is ZombieEntity:
		return raw as ZombieEntity
	return null


func _handle_request_sfx(sfx_name: String) -> void:
	_emit_bus(&"sfx_requested", [sfx_name])


func _handle_spawn_vfx(scene_path: String, world_pos: Vector2) -> void:
	if _vfx_manager != null and not scene_path.is_empty():
		_vfx_manager.spawn_vfx(scene_path, world_pos)


func _cell_to_world_continuous(cell_pos: Vector2) -> Vector2:
	return _grid.continuous_cell_to_world(cell_pos)


func _handle_apply_slow_to_zombie(zombie_sim_id: int, slow_factor: float, duration: float) -> void:
	var zombie: ZombieEntity = _get_zombie_by_sim_id(zombie_sim_id) as ZombieEntity
	if zombie != null and not zombie.is_dead:
		zombie.apply_slow(slow_factor, duration)


# ------------------------------------------------------------------------------
# LaneSimulator Event & Damage Interception Handling
# ------------------------------------------------------------------------------

func _on_before_sim_damage(dmg_ctx: DamageContext) -> void:
	var plant: PlantEntity = _get_plant_by_sim_id(dmg_ctx.target_sim_id) as PlantEntity
	if plant != null and not plant.is_dead:
		plant.notify_before_damage(dmg_ctx)
		return
	var zombie: ZombieEntity = _get_zombie_by_sim_id(dmg_ctx.target_sim_id) as ZombieEntity
	if zombie != null and not zombie.is_dead:
		zombie.notify_before_damage(dmg_ctx)


func _process_sim_events(events: Array[Dictionary]) -> void:
	for ev: Dictionary in events:
		if _level_ended or not _level_active:
			break
		var ev_type: String = str(ev.get("type", ""))
		match ev_type:
			"projectile_hit":
				var shot_id: int = _dict_int(ev.get("entity_id", -1), -1)
				var target_id: int = _dict_int(ev.get("target_id", -1), -1)
				var src_unit_id: int = _dict_int(ev.get("source_unit_id", -1), -1)
				var proj_id: String = str(ev.get("projectile_id", ""))
				var hit_cell: Vector2 = _dict_vec2(ev.get("position", Vector2.ZERO))
				var hit_world: Vector2 = _grid.continuous_cell_to_world(hit_cell) + Vector2(0.0, -20.0)

				var p_data: ProjectileData = _reg_get_projectile(proj_id)
				if p_data != null and not p_data.has_behavior("explode_on_hit"):
					if _vfx_manager != null and not p_data.vfx_scene.is_empty():
						_vfx_manager.spawn_vfx(p_data.vfx_scene, hit_world)
					_emit_bus(&"sfx_requested", ["hit"])

				if src_unit_id > 0:
					var firing_plant: PlantEntity = _get_plant_by_sim_id(src_unit_id) as PlantEntity
					if firing_plant != null and not firing_plant.is_dead:
						firing_plant.notify_projectile_hit_target(target_id, proj_id, hit_world)

				if not _sim.has_projectile(shot_id):
					_remove_projectile_visual(shot_id)

			"projectile_exploded":
				var shot_id: int = _dict_int(ev.get("entity_id", -1), -1)
				var pos_cell: Vector2 = _dict_vec2(ev.get("position", Vector2.ZERO))
				var radius_cells: float = _dict_float(ev.get("radius", 1.0), 1.0)
				var world_pos: Vector2 = _grid.continuous_cell_to_world(pos_cell)
				if _vfx_manager != null:
					_vfx_manager.spawn_explosion(world_pos, radius_cells * CELL_SIZE.x, false)
				trigger_camera_shake(6.5, 0.16)
				_emit_bus(&"sfx_requested", ["explosion"])
				if not _sim.has_projectile(shot_id):
					_remove_projectile_visual(shot_id)

			"unit_damaged":
				var uid: int = _dict_int(ev.get("entity_id", -1), -1)
				var amount: float = _dict_float(ev.get("amount", 0.0), 0.0)
				var dmg_type: String = str(ev.get("damage_type", "normal"))
				# Sync from live LaneSimulator state so earlier queued snapshots never overwrite
				# fresher HP/armor values updated by nested explosions or heals in the same tick.
				var is_live: bool = _sim.is_unit_alive(uid)
				var live_snap: Dictionary = _sim.get_unit(uid) if is_live else {}
				var hp: float = _dict_float(live_snap.get("hp", 0.0), 0.0) if is_live else 0.0
				var armor: float = _dict_float(live_snap.get("armor", 0.0), 0.0) if is_live else 0.0
				var second_armor: float = _sim.get_unit_second_armor(uid) if is_live else 0.0

				var zombie: ZombieEntity = _get_zombie_by_sim_id(uid) as ZombieEntity
				if zombie != null and not zombie.is_dead:
					zombie.sync_damage_state(hp, armor, second_armor, amount, dmg_type)
					_emit_bus(&"zombie_damaged", [uid, zombie.lane, zombie.current_hp, zombie.max_hp, zombie.armor_hp])
				else:
					var plant: PlantEntity = _get_plant_by_sim_id(uid) as PlantEntity
					if plant != null and not plant.is_dead:
						plant.sync_armor(armor)
						plant.sync_hp(hp)
						plant.notify_damaged(amount, dmg_type)
						_emit_bus(&"plant_damaged", [uid, plant.lane, plant.col, plant.current_hp, plant.max_hp])

			"unit_died":
				var uid: int = _dict_int(ev.get("entity_id", -1), -1)
				var is_ash: bool = ev.get("is_ash", false) == true
				var zombie: ZombieEntity = _get_zombie_by_sim_id(uid) as ZombieEntity
				if zombie != null and not zombie.is_dead:
					_handle_zombie_killed(zombie, is_ash)
				else:
					var plant: PlantEntity = _get_plant_by_sim_id(uid) as PlantEntity
					if plant != null and not plant.is_dead:
						_remove_plant_internal(uid, "killed")

			"unit_exited":
				var uid: int = _dict_int(ev.get("entity_id", -1), -1)
				var zombie: ZombieEntity = _get_zombie_by_sim_id(uid) as ZombieEntity
				if zombie != null and not zombie.is_dead:
					var breached_lane: int = zombie.lane
					_trigger_level_defeat(breached_lane)


func _sync_entity_transforms() -> void:
	var z_ids: Array = _zombies_by_id.keys()
	for i: int in range(z_ids.size()):
		var id_raw: Variant = z_ids[i]
		if not (id_raw is int):
			continue
		var zid: int = id_raw
		var z: ZombieEntity = _zombies_by_id[zid] as ZombieEntity
		if z == null or z.is_dead:
			continue
		var snap: Dictionary = _sim.get_unit(zid)
		if snap.is_empty():
			continue
		var pos_cell: Vector2 = _dict_vec2(snap.get("position", z.pos_cell))
		z.pos_cell = pos_cell
		z.position = _grid.continuous_cell_to_world(pos_cell)

	var p_ids: Array = _projectiles_by_id.keys()
	for i: int in range(p_ids.size()):
		var id_raw: Variant = p_ids[i]
		if not (id_raw is int):
			continue
		var pid: int = id_raw
		var proj: ProjectileEntity = _projectiles_by_id[pid] as ProjectileEntity
		if not _sim.has_projectile(pid):
			_remove_projectile_visual(pid)
			continue
		var snap: Dictionary = _sim.get_projectile(pid)
		var pos_cell: Vector2 = _dict_vec2(snap.get("position", Vector2.ZERO))
		if proj != null and is_instance_valid(proj):
			proj.sync_world_position(_grid.continuous_cell_to_world(pos_cell))


func _remove_projectile_visual(sim_id: int) -> void:
	var raw: Variant = _projectiles_by_id.get(sim_id, null)
	_projectiles_by_id.erase(sim_id)
	if raw is ProjectileEntity and is_instance_valid(raw as ProjectileEntity):
		(raw as ProjectileEntity).queue_free()


# ------------------------------------------------------------------------------
# Wave Callbacks & PvZ Fusion Dynamic Early-Advance Logic
# ------------------------------------------------------------------------------

func _on_wave_activated(wave_index: int, total_waves: int, is_flag: bool) -> void:
	_current_wave_index = wave_index
	_wave_start_time = _sim_time
	_wave_early_triggered = false

	var wave_data: WaveData = _current_level.get_wave(wave_index) if _current_level != null else null
	var total_hp: float = _compute_wave_total_weighted_hp(wave_data)
	_wave_hp_initial = total_hp
	_wave_pending_hp[wave_index] = total_hp

	if _current_level != null and wave_data != null:
		var min_ratio: float = _current_level.get_effective_hp_threshold(wave_data)
		var max_ratio: float = _current_level.get_effective_hp_threshold_max(wave_data)
		if min_ratio == max_ratio:
			_wave_hp_threshold = min_ratio
		elif _deterministic_mode:
			_wave_hp_threshold = (min_ratio + max_ratio) * 0.5
		else:
			_wave_hp_threshold = _rng.randf_range(min_ratio, max_ratio)
	else:
		_wave_hp_threshold = 0.5

	_emit_bus(&"wave_started", [wave_index, total_waves, is_flag])
	var ratio: float = float(wave_index) / float(maxi(1, total_waves))
	_emit_bus(&"wave_progress_changed", [wave_index, total_waves, ratio])

	if is_flag:
		_emit_bus(&"huge_wave_approaching", [wave_index])
		_emit_bus(&"sfx_requested", ["huge_wave"])
	elif wave_index == total_waves and not _final_wave_banner_sent:
		_final_wave_banner_sent = true
		_emit_bus(&"final_wave_approaching", [])


func _on_wave_spawn_requested(zombie_id: String, lane: int, wave_index: int) -> void:
	if _current_level == null:
		return
	var z_data: ZombieData = _reg_get_zombie(zombie_id)
	if z_data != null:
		var z_weight: float = z_data.max_hp + z_data.armor_hp + _current_level.second_armor_hp_weight * z_data.second_armor_hp
		var pending: float = _dict_float(_wave_pending_hp.get(wave_index, 0.0), 0.0)
		_wave_pending_hp[wave_index] = maxf(0.0, pending - z_weight)

	if wave_index == _current_level.wave_count and not _final_wave_banner_sent:
		_final_wave_banner_sent = true
		_emit_bus(&"final_wave_approaching", [])

	var grant_pf: bool = false
	if _is_plant_food_wave(wave_index) and not _wave_plant_food_spawned.has(wave_index):
		if zombie_id != "flag_zombie":
			grant_pf = true

	var spawned_z: ZombieEntity = spawn_zombie_direct(zombie_id, lane, ZOMBIE_SPAWN_X_CELL, wave_index, grant_pf)
	if spawned_z != null and grant_pf:
		_wave_plant_food_spawned[wave_index] = true


func _on_wave_schedule_finished() -> void:
	_schedule_finished = true


func _is_plant_food_wave(wave_index: int) -> bool:
	if _current_level != null and not _current_level.plant_food_waves.is_empty():
		return _current_level.plant_food_waves.has(wave_index)
	if PLANT_FOOD_WAVES.has(wave_index):
		return true
	if wave_index > 20:
		if _current_level != null and wave_index == _current_level.wave_count:
			return true
		if (wave_index % 3) == 0 or (wave_index % 10) == 0:
			return true
	return false


func _compute_wave_total_weighted_hp(wave_data: WaveData) -> float:
	if wave_data == null or _current_level == null:
		return 0.0
	var total: float = 0.0
	var sec_w: float = _current_level.second_armor_hp_weight
	for entry: SpawnEntry in wave_data.spawns:
		if entry == null:
			continue
		var z_data: ZombieData = _reg_get_zombie(entry.zombie_id)
		if z_data == null:
			continue
		var unit_hp: float = z_data.max_hp + z_data.armor_hp + sec_w * z_data.second_armor_hp
		total += unit_hp * float(entry.count)
	return total


func get_wave_remaining_weighted_hp(wave_index: int) -> float:
	if _current_level == null:
		return 0.0
	var total: float = _dict_float(_wave_pending_hp.get(wave_index, 0.0), 0.0)
	var sec_w: float = _current_level.second_armor_hp_weight
	for z: ZombieEntity in get_active_zombies():
		if z.wave_index == wave_index:
			total += z.get_weighted_hp(sec_w)
	return total


func _evaluate_dynamic_wave_advance() -> void:
	if _current_level == null or _wave_early_triggered:
		return
	if _current_wave_index <= 0 or _current_wave_index >= _current_level.wave_count:
		return
	var wave_elapsed: float = _sim_time - _wave_start_time
	if wave_elapsed < _current_level.wave_min_interval:
		return
	var remaining_hp: float = get_wave_remaining_weighted_hp(_current_wave_index)
	if _wave_hp_threshold <= 0.0:
		# Pre-huge waves (W9/W19): advance immediately upon 100% kill (preserving 30s max deadline).
		if remaining_hp <= 1e-4:
			_wave_early_triggered = true
			_wave_manager.clamp_next_activation_delay(0.0)
	elif remaining_hp <= _wave_hp_initial * _wave_hp_threshold + 1e-4:
		_wave_early_triggered = true
		_wave_manager.clamp_next_activation_delay(_current_level.wave_early_advance_delay)


# ------------------------------------------------------------------------------
# Lawnmowers, Breaches, Sun Orbs, Cooldowns, Victory & Defeat
# ------------------------------------------------------------------------------

func _spawn_lane_mowers(rows: int) -> void:
	for lane: int in range(rows):
		var mower: LawnMower = LawnMower.new()
		var world_pos: Vector2 = _grid.continuous_cell_to_world(Vector2(MOWER_X_CELL, float(lane)))
		mower.setup(lane, MOWER_X_CELL, world_pos)
		_mowers_container.add_child(mower)
		_mowers.append(mower)


func _tick_mowers_and_breaches(dt: float) -> void:
	var zombies_snapshot: Array[ZombieEntity] = get_active_zombies()
	for mower: LawnMower in _mowers:
		if not is_instance_valid(mower):
			continue
		if mower.is_active():
			var prev_x: float = mower.x_cell
			mower.advance_mower(dt, _grid)
			var cur_x: float = mower.x_cell
			for z: ZombieEntity in zombies_snapshot:
				if not is_instance_valid(z) or z.is_dead or z.lane != mower.lane:
					continue
				if z.pos_cell.x >= prev_x - 0.5 and z.pos_cell.x <= cur_x + 0.45:
					_handle_apply_direct_damage(z.entity_id, 99999.0, "mower", -1, true, false)

	for z: ZombieEntity in get_active_zombies():
		if z.is_dead:
			continue
		var lane_idx: int = z.lane
		var mower: LawnMower = _mowers[lane_idx] if lane_idx >= 0 and lane_idx < _mowers.size() else null
		if mower != null and mower.is_idle() and z.pos_cell.x <= MOWER_X_CELL + 0.35:
			if mower.trigger():
				_emit_bus(&"lane_mower_triggered", [lane_idx])
				_emit_bus(&"sfx_requested", ["mower"])
				_handle_apply_direct_damage(z.entity_id, 99999.0, "mower", -1, true, false)
		elif z.pos_cell.x <= BREACH_X_CELL and (mower == null or mower.is_spent()):
			_trigger_level_defeat(lane_idx)
			return


func _tick_seed_cooldowns(dt: float) -> void:
	var keys: Array = _seed_cooldowns.keys()
	for i: int in range(keys.size()):
		var k: Variant = keys[i]
		if not (k is String):
			continue
		var plant_id: String = k
		var rem: float = _dict_float(_seed_cooldowns.get(plant_id, 0.0), 0.0)
		if rem <= 0.0:
			continue
		rem = maxf(0.0, rem - dt)
		_seed_cooldowns[plant_id] = rem
		var total: float = _dict_float(_seed_cooldown_totals.get(plant_id, 1.0), 1.0)
		_emit_bus(&"seed_cooldown_updated", [plant_id, rem, total])


func _tick_sun_orbs(dt: float) -> void:
	for i: int in range(_sun_orbs.size() - 1, -1, -1):
		var orb: SunOrb = _sun_orbs[i]
		if not is_instance_valid(orb) or orb.is_expired:
			_sun_orbs.remove_at(i)
			continue
		orb.tick_orb(dt)
		if orb.is_expired:
			_sun_orbs.remove_at(i)


func _tick_plant_food_orbs(dt: float) -> void:
	for i: int in range(_plant_food_orbs.size() - 1, -1, -1):
		var orb: PlantFoodOrb = _plant_food_orbs[i]
		if not is_instance_valid(orb) or orb.is_expired:
			_plant_food_orbs.remove_at(i)
			continue
		orb.tick_orb(dt)
		if orb.is_expired:
			_plant_food_orbs.remove_at(i)


func _tick_dying_corpses(dt: float) -> void:
	for i: int in range(_dying_corpses.size() - 1, -1, -1):
		var entry: Dictionary = _dying_corpses[i]
		var timer: float = _dict_float(entry.get("timer", 0.0), 0.0) - dt
		entry["timer"] = timer
		if timer <= 0.0:
			var node_raw: Variant = entry.get("node", null)
			if node_raw is Node and is_instance_valid(node_raw as Node):
				(node_raw as Node).queue_free()
			_dying_corpses.remove_at(i)


func _get_sun_target_world_pos() -> Vector2:
	if _has_sun_hud_target and _touch_input != null and _touch_input.is_inside_tree():
		return _touch_input.viewport_to_local(_sun_hud_target_viewport)
	return _sun_hud_target_viewport


func _get_plant_food_target_world_pos() -> Vector2:
	if _has_plant_food_hud_target and _touch_input != null and _touch_input.is_inside_tree():
		return _touch_input.viewport_to_local(_plant_food_hud_target_viewport)
	return _plant_food_hud_target_viewport


func _on_sun_orb_arrived(_orb: SunOrb, amount: int, target_pos: Vector2) -> void:
	if _vfx_manager != null:
		_vfx_manager.spawn_sun_pop(target_pos, amount)


func _on_plant_food_orb_auto_collect(orb: PlantFoodOrb) -> void:
	if is_instance_valid(orb) and not orb.is_collected and not orb.is_expired:
		_collect_single_plant_food_orb(orb)


func _on_plant_food_orb_arrived(_orb: PlantFoodOrb, target_pos: Vector2) -> void:
	if _vfx_manager != null:
		_vfx_manager.spawn_fusion_burst(target_pos, false)


func _collect_single_plant_food_orb(orb: PlantFoodOrb) -> bool:
	if _is_gameplay_paused() or orb == null or orb.is_collected or orb.is_expired:
		return false
	orb.collect(_get_plant_food_target_world_pos())
	add_plant_food(1)
	_emit_bus(&"sfx_requested", ["plant_food"])
	return true


## Collects all uncollected sun orbs within generous touch/swipe radius of world_pos.
func collect_sun_at_world_pos(world_pos: Vector2) -> int:
	if _is_gameplay_paused() or not world_pos.is_finite():
		return 0
	var collected_total: int = 0
	var hud_target: Vector2 = _get_sun_target_world_pos()
	for orb: SunOrb in _sun_orbs:
		if not is_instance_valid(orb) or orb.is_collected or orb.is_expired:
			continue
		if orb.contains_world_point(world_pos):
			var amt: int = orb.amount
			var orb_pos: Vector2 = orb.position
			orb.collect(hud_target)
			collected_total += amt
			add_sun(amt)
			_emit_bus(&"sun_collected", [amt, orb_pos])
			_emit_bus(&"sfx_requested", ["sun_collect"])
	return collected_total


## Collects all uncollected Plant Food leaves within generous touch/swipe radius of world_pos.
func collect_plant_food_at_world_pos(world_pos: Vector2) -> int:
	if _is_gameplay_paused() or not world_pos.is_finite():
		return 0
	var collected_count: int = 0
	for orb: PlantFoodOrb in _plant_food_orbs:
		if not is_instance_valid(orb) or orb.is_collected or orb.is_expired:
			continue
		if orb.contains_world_point(world_pos):
			if _collect_single_plant_food_orb(orb):
				collected_count += 1
	return collected_count


func _trigger_level_victory() -> void:
	if _level_ended:
		return
	_level_ended = true
	_clear_selection_and_drag()
	if _touch_input != null:
		_touch_input.cancel_pointer()
	var unlocked: PackedStringArray = PackedStringArray()
	if _current_level != null:
		for p_id: String in _current_level.unlocked_plants:
			unlocked.append(p_id)
	_emit_bus(&"sfx_requested", ["victory"])
	_emit_bus(&"level_completed", [_current_level_number, unlocked])


func _trigger_level_defeat(breached_lane: int) -> void:
	if _level_ended:
		return
	_level_ended = true
	_clear_selection_and_drag()
	if _touch_input != null:
		_touch_input.cancel_pointer()
	_emit_bus(&"sfx_requested", ["defeat"])
	_emit_bus(&"level_failed", [_current_level_number, breached_lane])


# ------------------------------------------------------------------------------
# Input, Tile Highlighting & Seed Drag Handoff
# ------------------------------------------------------------------------------

func _on_touch_pointer_started(cell: Vector2i, local_pos: Vector2) -> void:
	if _is_gameplay_paused() or not _level_active or _level_ended:
		return
	if _intro_active:
		skip_level_intro()
		return
	if _drag_active or _plant_food_drag_active:
		return
	if _selected_seed_id.is_empty() and not _shovel_active and not _plant_food_selected:
		_sun_swipe_active = true
		collect_sun_at_world_pos(local_pos)
		collect_plant_food_at_world_pos(local_pos)
		return
	_update_preview_for_cell(cell, _selected_seed_id, _shovel_active, _plant_food_selected)


func _on_touch_pointer_moved(cell: Vector2i, local_pos: Vector2) -> void:
	if _is_gameplay_paused() or not _level_active or _level_ended or _intro_active or _drag_active or _plant_food_drag_active:
		return
	if _sun_swipe_active:
		collect_sun_at_world_pos(local_pos)
		collect_plant_food_at_world_pos(local_pos)
		return
	_update_preview_for_cell(cell, _selected_seed_id, _shovel_active, _plant_food_selected)


func _on_touch_pointer_released(cell: Vector2i, local_pos: Vector2, cancelled: bool) -> void:
	if _sun_swipe_active:
		if not cancelled and not _is_gameplay_paused():
			collect_sun_at_world_pos(local_pos)
			collect_plant_food_at_world_pos(local_pos)
		_sun_swipe_active = false
		return
	if _is_gameplay_paused() or not _level_active or _level_ended or _intro_active or _drag_active or _plant_food_drag_active:
		_clear_highlight()
		return
	_clear_highlight()
	if cancelled or cell == LawnGrid.INVALID_CELL:
		return

	if _plant_food_selected:
		var pf_res: Dictionary = try_activate_plant_food(cell.y, cell.x)
		if pf_res.get("ok", false) == true:
			_plant_food_selected = false
			_emit_bus(&"plant_food_selected", [false])
		return

	if _shovel_active:
		if try_shovel(cell.y, cell.x):
			_shovel_active = false
			_emit_bus(&"shovel_toggled", [false])
		return

	if not _selected_seed_id.is_empty():
		var res: Dictionary = try_place_or_fuse(cell.y, cell.x, _selected_seed_id)
		if res.get("ok", false) == true:
			_selected_seed_id = ""
			_emit_bus(&"seed_selection_cleared", [])


func _on_touch_hover_moved(cell: Vector2i, _local_pos: Vector2) -> void:
	if _is_gameplay_paused() or not _level_active or _level_ended or _intro_active or _drag_active or _plant_food_drag_active:
		return
	if _shovel_active or _plant_food_selected or not _selected_seed_id.is_empty():
		_update_preview_for_cell(cell, _selected_seed_id, _shovel_active, _plant_food_selected)
	else:
		_clear_highlight()


func _on_touch_right_clicked(_local_pos: Vector2) -> void:
	if _is_gameplay_paused():
		return
	if _intro_active:
		skip_level_intro()
		return
	if _drag_active or _plant_food_drag_active or not _selected_seed_id.is_empty() or _shovel_active or _plant_food_selected:
		_clear_selection_and_drag()
		_emit_bus(&"sfx_requested", ["ui_cancel"])


func _on_touch_off_grid_pressed(local_pos: Vector2) -> void:
	if _is_gameplay_paused() or not _level_active or _level_ended:
		return
	if _intro_active:
		skip_level_intro()
		return
	if _drag_active or _plant_food_drag_active:
		return
	if _touch_input != null and _touch_input.has_active_pointer():
		return
	var got_sun: int = collect_sun_at_world_pos(local_pos)
	var got_pf: int = collect_plant_food_at_world_pos(local_pos)
	if got_sun > 0 or got_pf > 0:
		return
	if not _selected_seed_id.is_empty() or _shovel_active or _plant_food_selected:
		_clear_selection_and_drag()


func _on_bus_seed_selected(plant_id: String) -> void:
	if _is_gameplay_paused() or not _level_active or _level_ended or _intro_active:
		return
	_selected_seed_id = plant_id
	_drag_active = false
	_drag_plant_id = ""
	_drag_pointer_index = -1
	_plant_food_drag_active = false
	_plant_food_drag_pointer_index = -1
	_clear_highlight()
	if _shovel_active:
		_shovel_active = false
		_emit_bus(&"shovel_toggled", [false])
	if _plant_food_selected:
		_plant_food_selected = false
		_emit_bus(&"plant_food_selected", [false])


func _on_bus_seed_selection_cleared() -> void:
	_selected_seed_id = ""
	if not _drag_active and not _shovel_active and not _plant_food_selected and not _plant_food_drag_active:
		_clear_highlight()


func _on_bus_shovel_toggled(is_active: bool) -> void:
	if _is_gameplay_paused() or _intro_active:
		if not is_active:
			_shovel_active = false
			_clear_highlight()
		return
	_shovel_active = is_active
	if is_active:
		var had_seed: bool = not _selected_seed_id.is_empty()
		var had_pf: bool = _plant_food_selected
		_selected_seed_id = ""
		_drag_active = false
		_drag_plant_id = ""
		_drag_pointer_index = -1
		_plant_food_selected = false
		_plant_food_drag_active = false
		_plant_food_drag_pointer_index = -1
		_clear_highlight()
		if had_seed:
			_emit_bus(&"seed_selection_cleared", [])
		if had_pf:
			_emit_bus(&"plant_food_selected", [false])
	else:
		_clear_highlight()


func _on_bus_seed_drag_started(plant_id: String, pointer_index: int, viewport_position: Vector2) -> void:
	if _is_gameplay_paused() or not _level_active or _level_ended or _intro_active or _drag_active or _plant_food_drag_active:
		return
	_drag_active = true
	_drag_plant_id = plant_id
	_drag_pointer_index = pointer_index
	if not _selected_seed_id.is_empty():
		_selected_seed_id = ""
		_emit_bus(&"seed_selection_cleared", [])
	if _shovel_active:
		_shovel_active = false
		_emit_bus(&"shovel_toggled", [false])
	if _plant_food_selected:
		_plant_food_selected = false
		_emit_bus(&"plant_food_selected", [false])
	var world_pos: Vector2 = _drag_viewport_to_world(viewport_position, pointer_index)
	_update_preview_for_cell(_grid.world_to_cell(world_pos), _drag_plant_id, false, false)


func _on_bus_seed_drag_moved(_plant_id: String, pointer_index: int, viewport_position: Vector2) -> void:
	if _is_gameplay_paused() or not _drag_active or pointer_index != _drag_pointer_index:
		return
	var world_pos: Vector2 = _drag_viewport_to_world(viewport_position, pointer_index)
	_update_preview_for_cell(_grid.world_to_cell(world_pos), _drag_plant_id, false, false)


func _on_bus_seed_drag_ended(_plant_id: String, pointer_index: int, viewport_position: Vector2, cancelled: bool) -> void:
	if not _drag_active or pointer_index != _drag_pointer_index:
		return
	var active_plant_id: String = _drag_plant_id
	_drag_active = false
	_drag_plant_id = ""
	_drag_pointer_index = -1
	_clear_highlight()
	if cancelled or _is_gameplay_paused() or not _level_active or _level_ended or _intro_active:
		return
	var world_pos: Vector2 = _drag_viewport_to_world(viewport_position, pointer_index)
	var cell: Vector2i = _grid.world_to_cell(world_pos)
	if cell == LawnGrid.INVALID_CELL:
		return
	try_place_or_fuse(cell.y, cell.x, active_plant_id)


func _on_bus_plant_food_selected(is_active: bool) -> void:
	if _is_gameplay_paused() or _intro_active:
		if not is_active:
			_plant_food_selected = false
			_clear_highlight()
		return
	if is_active and (_plant_food_count <= 0 or not _level_active or _level_ended):
		_plant_food_selected = false
		_emit_bus(&"plant_food_selected", [false])
		_emit_bus(&"sfx_requested", ["error"])
		return
	_plant_food_selected = is_active
	if is_active:
		var had_seed: bool = not _selected_seed_id.is_empty()
		var had_shovel: bool = _shovel_active
		_selected_seed_id = ""
		_shovel_active = false
		_drag_active = false
		_drag_plant_id = ""
		_drag_pointer_index = -1
		_plant_food_drag_active = false
		_plant_food_drag_pointer_index = -1
		_clear_highlight()
		if had_seed:
			_emit_bus(&"seed_selection_cleared", [])
		if had_shovel:
			_emit_bus(&"shovel_toggled", [false])
	else:
		_clear_highlight()


func _on_bus_plant_food_drag_started(pointer_index: int, viewport_position: Vector2) -> void:
	if _is_gameplay_paused() or not _level_active or _level_ended or _intro_active or _drag_active or _plant_food_drag_active:
		return
	if _plant_food_count <= 0:
		_emit_bus(&"sfx_requested", ["error"])
		return
	_plant_food_drag_active = true
	_plant_food_drag_pointer_index = pointer_index
	if not _selected_seed_id.is_empty():
		_selected_seed_id = ""
		_emit_bus(&"seed_selection_cleared", [])
	if _shovel_active:
		_shovel_active = false
		_emit_bus(&"shovel_toggled", [false])
	if _plant_food_selected:
		_plant_food_selected = false
		_emit_bus(&"plant_food_selected", [false])
	var world_pos: Vector2 = _drag_viewport_to_world(viewport_position, pointer_index)
	_update_preview_for_cell(_grid.world_to_cell(world_pos), "", false, true)


func _on_bus_plant_food_drag_moved(pointer_index: int, viewport_position: Vector2) -> void:
	if _is_gameplay_paused() or not _plant_food_drag_active or pointer_index != _plant_food_drag_pointer_index:
		return
	var world_pos: Vector2 = _drag_viewport_to_world(viewport_position, pointer_index)
	_update_preview_for_cell(_grid.world_to_cell(world_pos), "", false, true)


func _on_bus_plant_food_drag_ended(pointer_index: int, viewport_position: Vector2, cancelled: bool) -> void:
	if not _plant_food_drag_active or pointer_index != _plant_food_drag_pointer_index:
		return
	_plant_food_drag_active = false
	_plant_food_drag_pointer_index = -1
	_clear_highlight()
	if cancelled or _is_gameplay_paused() or not _level_active or _level_ended or _intro_active:
		return
	var world_pos: Vector2 = _drag_viewport_to_world(viewport_position, pointer_index)
	var cell: Vector2i = _grid.world_to_cell(world_pos)
	if cell == LawnGrid.INVALID_CELL:
		return
	try_activate_plant_food(cell.y, cell.x)


func _on_bus_sun_hud_target_updated(viewport_position: Vector2) -> void:
	if viewport_position.is_finite():
		_sun_hud_target_viewport = viewport_position
		_has_sun_hud_target = true


func _on_bus_plant_food_hud_target_updated(viewport_position: Vector2) -> void:
	if viewport_position.is_finite():
		_plant_food_hud_target_viewport = viewport_position
		_has_plant_food_hud_target = true


func _drag_viewport_to_world(viewport_position: Vector2, pointer_index: int) -> Vector2:
	var local_pos: Vector2 = viewport_position
	if _touch_input != null and _touch_input.is_inside_tree():
		local_pos = _touch_input.viewport_to_local(viewport_position)
	# Apply -72px upward visual lift on touch drags (pointer_index >= 0) so thumb never occludes target cell.
	if pointer_index >= 0:
		local_pos += Vector2(0.0, TOUCH_DRAG_Y_OFFSET)
	return local_pos


func _update_preview_for_cell(cell: Vector2i, plant_id: String, shovel_mode: bool, plant_food_mode: bool = false) -> void:
	if cell == LawnGrid.INVALID_CELL:
		_clear_highlight()
		return

	var state: String = "none"
	var preview_id: String = ""
	if plant_food_mode:
		state = "plant_food" if get_plant_at(cell.y, cell.x) != null else "invalid"
	elif shovel_mode:
		state = "shovel" if get_plant_at(cell.y, cell.x) != null else "invalid"
	elif not plant_id.is_empty():
		var eval: Dictionary = evaluate_cell_placement(cell.y, cell.x, plant_id)
		state = str(eval.get("state", "invalid"))
		preview_id = str(eval.get("result_plant_id", ""))

	if cell == _last_preview_cell and state == _last_preview_state and preview_id == _last_preview_result_id:
		return
	_last_preview_cell = cell
	_last_preview_state = state
	_last_preview_result_id = preview_id

	if _lawn_visuals != null:
		_lawn_visuals.set_tile_highlight(cell.y, cell.x, state, preview_id)

	var is_fusion: bool = (state == "fusion")
	_emit_bus(&"fusion_preview_updated", [is_fusion, cell.y, cell.x, preview_id if is_fusion else ""])


func _clear_highlight() -> void:
	if _last_preview_state == "none" and _last_preview_cell == LawnGrid.INVALID_CELL:
		return
	_last_preview_cell = LawnGrid.INVALID_CELL
	_last_preview_state = "none"
	_last_preview_result_id = ""
	if _lawn_visuals != null:
		_lawn_visuals.clear_tile_highlight()
	_emit_bus(&"fusion_preview_updated", [false, -1, -1, ""])


func _clear_selection_and_drag() -> void:
	var had_seed: bool = not _selected_seed_id.is_empty()
	var had_shovel: bool = _shovel_active
	var had_pf: bool = _plant_food_selected
	_selected_seed_id = ""
	_shovel_active = false
	_plant_food_selected = false
	_drag_active = false
	_drag_plant_id = ""
	_drag_pointer_index = -1
	_plant_food_drag_active = false
	_plant_food_drag_pointer_index = -1
	_sun_swipe_active = false
	_clear_highlight()
	if had_seed:
		_emit_bus(&"seed_selection_cleared", [])
	if had_shovel:
		_emit_bus(&"shovel_toggled", [false])
	if had_pf:
		_emit_bus(&"plant_food_selected", [false])


# ------------------------------------------------------------------------------
# Node Bootstrap & Signal Wiring
# ------------------------------------------------------------------------------

func _ensure_scene_nodes() -> void:
	if _nodes_initialized:
		return
	_nodes_initialized = true

	if _camera == null:
		_camera = get_node_or_null("Camera2D") as Camera2D
	if _camera == null:
		_camera = Camera2D.new()
		_camera.name = "Camera2D"
		_camera.position = Vector2(960.0, 540.0)
		add_child(_camera)

	if _lawn_visuals == null:
		_lawn_visuals = get_node_or_null("LawnVisuals") as LawnVisuals
	if _lawn_visuals == null:
		_lawn_visuals = LawnVisuals.new()
		_lawn_visuals.name = "LawnVisuals"
		add_child(_lawn_visuals)

	if _wave_manager == null:
		_wave_manager = get_node_or_null("WaveManager") as WaveManager
	if _wave_manager == null:
		_wave_manager = WaveManager.new()
		_wave_manager.name = "WaveManager"
		add_child(_wave_manager)

	if _touch_input == null:
		_touch_input = get_node_or_null("TouchInputController") as TouchInputController
	if _touch_input == null:
		_touch_input = TouchInputController.new()
		_touch_input.name = "TouchInputController"
		add_child(_touch_input)

	if _entities_layer == null:
		_entities_layer = get_node_or_null("EntitiesLayer") as Node2D
	if _entities_layer == null:
		_entities_layer = Node2D.new()
		_entities_layer.name = "EntitiesLayer"
		_entities_layer.y_sort_enabled = true
		add_child(_entities_layer)

	if _mowers_container == null:
		_mowers_container = _ensure_child_node2d(_entities_layer, "MowersContainer", true)
	if _plants_container == null:
		_plants_container = _ensure_child_node2d(_entities_layer, "PlantsContainer", true)
	if _zombies_container == null:
		_zombies_container = _ensure_child_node2d(_entities_layer, "ZombiesContainer", true)
	if _projectiles_container == null:
		_projectiles_container = _ensure_child_node2d(_entities_layer, "ProjectilesContainer", false)
		_projectiles_container.z_index = 40
	if _sun_orbs_container == null:
		_sun_orbs_container = _ensure_child_node2d(_entities_layer, "SunOrbsContainer", false)
		_sun_orbs_container.z_index = 80
	if _intro_preview_container == null:
		_intro_preview_container = _ensure_child_node2d(_entities_layer, "IntroPreviewContainer", true)

	if _vfx_manager == null:
		_vfx_manager = get_node_or_null("VfxManager") as VfxManager
	if _vfx_manager == null:
		_vfx_manager = VfxManager.new()
		_vfx_manager.name = "VfxManager"
		_vfx_manager.z_index = 90
		add_child(_vfx_manager)


static func _ensure_child_node2d(parent: Node, child_name: String, y_sort: bool) -> Node2D:
	var existing: Node2D = parent.get_node_or_null(child_name) as Node2D
	if existing != null:
		return existing
	var node: Node2D = Node2D.new()
	node.name = child_name
	node.y_sort_enabled = y_sort
	parent.add_child(node)
	return node


func _connect_internal_signals() -> void:
	if _wave_manager != null:
		if not _wave_manager.wave_activated.is_connected(_on_wave_activated):
			_wave_manager.wave_activated.connect(_on_wave_activated)
		if not _wave_manager.spawn_requested.is_connected(_on_wave_spawn_requested):
			_wave_manager.spawn_requested.connect(_on_wave_spawn_requested)
		if not _wave_manager.schedule_finished.is_connected(_on_wave_schedule_finished):
			_wave_manager.schedule_finished.connect(_on_wave_schedule_finished)

	if _touch_input != null:
		if not _touch_input.pointer_started.is_connected(_on_touch_pointer_started):
			_touch_input.pointer_started.connect(_on_touch_pointer_started)
		if not _touch_input.pointer_moved.is_connected(_on_touch_pointer_moved):
			_touch_input.pointer_moved.connect(_on_touch_pointer_moved)
		if not _touch_input.pointer_released.is_connected(_on_touch_pointer_released):
			_touch_input.pointer_released.connect(_on_touch_pointer_released)
		if not _touch_input.hover_moved.is_connected(_on_touch_hover_moved):
			_touch_input.hover_moved.connect(_on_touch_hover_moved)
		if not _touch_input.right_clicked.is_connected(_on_touch_right_clicked):
			_touch_input.right_clicked.connect(_on_touch_right_clicked)
		if not _touch_input.off_grid_pressed.is_connected(_on_touch_off_grid_pressed):
			_touch_input.off_grid_pressed.connect(_on_touch_off_grid_pressed)


func _connect_event_bus() -> void:
	if _event_bus_connected:
		return
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	_event_bus_connected = true
	if bus.has_signal(&"seed_selected"):
		bus.connect(&"seed_selected", _on_bus_seed_selected)
	if bus.has_signal(&"seed_selection_cleared"):
		bus.connect(&"seed_selection_cleared", _on_bus_seed_selection_cleared)
	if bus.has_signal(&"shovel_toggled"):
		bus.connect(&"shovel_toggled", _on_bus_shovel_toggled)
	if bus.has_signal(&"seed_drag_started"):
		bus.connect(&"seed_drag_started", _on_bus_seed_drag_started)
	if bus.has_signal(&"seed_drag_moved"):
		bus.connect(&"seed_drag_moved", _on_bus_seed_drag_moved)
	if bus.has_signal(&"seed_drag_ended"):
		bus.connect(&"seed_drag_ended", _on_bus_seed_drag_ended)
	if bus.has_signal(&"plant_food_selected"):
		bus.connect(&"plant_food_selected", _on_bus_plant_food_selected)
	if bus.has_signal(&"plant_food_drag_started"):
		bus.connect(&"plant_food_drag_started", _on_bus_plant_food_drag_started)
	if bus.has_signal(&"plant_food_drag_moved"):
		bus.connect(&"plant_food_drag_moved", _on_bus_plant_food_drag_moved)
	if bus.has_signal(&"plant_food_drag_ended"):
		bus.connect(&"plant_food_drag_ended", _on_bus_plant_food_drag_ended)
	if bus.has_signal(&"sun_hud_target_updated"):
		bus.connect(&"sun_hud_target_updated", _on_bus_sun_hud_target_updated)
	if bus.has_signal(&"plant_food_hud_target_updated"):
		bus.connect(&"plant_food_hud_target_updated", _on_bus_plant_food_hud_target_updated)


func _disconnect_event_bus() -> void:
	if not _event_bus_connected:
		return
	_event_bus_connected = false
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	if bus.is_connected(&"seed_selected", _on_bus_seed_selected):
		bus.disconnect(&"seed_selected", _on_bus_seed_selected)
	if bus.is_connected(&"seed_selection_cleared", _on_bus_seed_selection_cleared):
		bus.disconnect(&"seed_selection_cleared", _on_bus_seed_selection_cleared)
	if bus.is_connected(&"shovel_toggled", _on_bus_shovel_toggled):
		bus.disconnect(&"shovel_toggled", _on_bus_shovel_toggled)
	if bus.is_connected(&"seed_drag_started", _on_bus_seed_drag_started):
		bus.disconnect(&"seed_drag_started", _on_bus_seed_drag_started)
	if bus.is_connected(&"seed_drag_moved", _on_bus_seed_drag_moved):
		bus.disconnect(&"seed_drag_moved", _on_bus_seed_drag_moved)
	if bus.is_connected(&"seed_drag_ended", _on_bus_seed_drag_ended):
		bus.disconnect(&"seed_drag_ended", _on_bus_seed_drag_ended)
	if bus.is_connected(&"plant_food_selected", _on_bus_plant_food_selected):
		bus.disconnect(&"plant_food_selected", _on_bus_plant_food_selected)
	if bus.is_connected(&"plant_food_drag_started", _on_bus_plant_food_drag_started):
		bus.disconnect(&"plant_food_drag_started", _on_bus_plant_food_drag_started)
	if bus.is_connected(&"plant_food_drag_moved", _on_bus_plant_food_drag_moved):
		bus.disconnect(&"plant_food_drag_moved", _on_bus_plant_food_drag_moved)
	if bus.is_connected(&"plant_food_drag_ended", _on_bus_plant_food_drag_ended):
		bus.disconnect(&"plant_food_drag_ended", _on_bus_plant_food_drag_ended)
	if bus.is_connected(&"sun_hud_target_updated", _on_bus_sun_hud_target_updated):
		bus.disconnect(&"sun_hud_target_updated", _on_bus_sun_hud_target_updated)
	if bus.is_connected(&"plant_food_hud_target_updated", _on_bus_plant_food_hud_target_updated):
		bus.disconnect(&"plant_food_hud_target_updated", _on_bus_plant_food_hud_target_updated)


func _get_event_bus() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/EventBus")
	return null


func _get_registry() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/FusionRegistry")
	return null


func _reg_get_level(level_number: int) -> LevelData:
	var reg: Node = _get_registry()
	if reg == null:
		return null
	var raw: Variant = reg.call(&"get_level", level_number)
	return raw as LevelData if raw is LevelData else null


func _reg_get_plant(plant_id: String) -> PlantData:
	var reg: Node = _get_registry()
	if reg == null:
		return null
	var raw: Variant = reg.call(&"get_plant", plant_id)
	return raw as PlantData if raw is PlantData else null


func _reg_get_projectile(projectile_id: String) -> ProjectileData:
	var reg: Node = _get_registry()
	if reg == null:
		return null
	var raw: Variant = reg.call(&"get_projectile", projectile_id)
	return raw as ProjectileData if raw is ProjectileData else null


func _reg_get_zombie(zombie_id: String) -> ZombieData:
	var reg: Node = _get_registry()
	if reg == null:
		return null
	var raw: Variant = reg.call(&"get_zombie", zombie_id)
	return raw as ZombieData if raw is ZombieData else null


func _reg_find_fusion(base_id: String, catalyst_id: String) -> FusionRecipe:
	var reg: Node = _get_registry()
	if reg == null:
		return null
	var raw: Variant = reg.call(&"find_fusion", base_id, catalyst_id)
	return raw as FusionRecipe if raw is FusionRecipe else null


func _reg_compute_inherited_hp(
	recipe: FusionRecipe,
	base_hp: float,
	base_max_hp: float,
	result_max_hp: float,
	catalyst_max_hp: float
) -> float:
	var reg: Node = _get_registry()
	if reg == null:
		return result_max_hp
	var raw: Variant = reg.call(&"compute_inherited_hp", recipe, base_hp, base_max_hp, result_max_hp, catalyst_max_hp)
	return _dict_float(raw, result_max_hp)


func _reg_mark_fusion_discovered(recipe_id: String) -> void:
	var reg: Node = _get_registry()
	if reg != null:
		reg.call(&"mark_fusion_discovered", recipe_id)


func _reg_mark_entity_discovered(category: String, entity_id: String) -> void:
	var reg: Node = _get_registry()
	if reg != null:
		reg.call(&"mark_entity_discovered", category, entity_id)


func _emit_bus(signal_name: StringName, args: Array) -> void:
	var bus: Node = _get_event_bus()
	if bus == null or not bus.has_signal(signal_name):
		return
	match args.size():
		0:
			bus.emit_signal(signal_name)
		1:
			bus.emit_signal(signal_name, args[0])
		2:
			bus.emit_signal(signal_name, args[0], args[1])
		3:
			bus.emit_signal(signal_name, args[0], args[1], args[2])
		4:
			bus.emit_signal(signal_name, args[0], args[1], args[2], args[3])
		5:
			bus.emit_signal(signal_name, args[0], args[1], args[2], args[3], args[4])
		6:
			bus.emit_signal(signal_name, args[0], args[1], args[2], args[3], args[4], args[5])
		7:
			bus.emit_signal(signal_name, args[0], args[1], args[2], args[3], args[4], args[5], args[6])


static func _free_node_dict(dict: Dictionary) -> void:
	var vals: Array = dict.values()
	dict.clear()
	for i: int in range(vals.size()):
		var v: Variant = vals[i]
		if v is Node and is_instance_valid(v as Node):
			(v as Node).queue_free()


static func _dict_float(raw: Variant, default_val: float) -> float:
	if raw is float:
		var fv: float = raw
		return fv
	if raw is int:
		var iv: int = raw
		return float(iv)
	return default_val


static func _dict_int(raw: Variant, default_val: int) -> int:
	if raw is int:
		var iv: int = raw
		return iv
	if raw is float:
		var fv: float = raw
		return int(fv)
	return default_val


static func _dict_vec2(raw: Variant) -> Vector2:
	if raw is Vector2:
		return raw
	return Vector2.ZERO


static func _extract_int_array(raw: Variant) -> Array[int]:
	var out: Array[int] = []
	if raw is Array:
		var arr: Array = raw
		for i: int in range(arr.size()):
			var v: Variant = arr[i]
			if v is int:
				var iv: int = v
				out.append(iv)
	return out
