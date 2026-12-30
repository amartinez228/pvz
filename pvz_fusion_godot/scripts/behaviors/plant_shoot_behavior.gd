class_name PlantShootBehavior
extends EntityBehavior

## Modular plant projectile shooter reading attack_rate and projectile_id from PlantData
## and volley/range/bidirectional parameters from behavior_params["shoot_projectile"].
## Supports independent forward and rear heads (Split Pea / Cherry Split),
## simulation-authoritative windup delays (0.3333s Peashooter-family, 0.75s Pea-Nut),
## and Sun-Pea's per-plant 3rd-hit sun drop counter.

const DEFAULT_WINDUP_SEC: float = 0.3333
const ROLLING_NUT_WINDUP_SEC: float = 0.75

# Forward head state
var _cooldown_timer: float = 0.0
var _is_winding_up: bool = false
var _windup_timer: float = 0.0
var _volley_remaining: int = 0
var _volley_timer: float = 0.0
var _shots_per_volley: int = 1
var _volley_interval: float = 0.16
var _range_cells: float = 9.0
var _detect_lane_zombies: bool = true
var _secondary_projectile_id: String = ""
var _secondary_chance: float = 0.0

# Optional independent rear head state (Split Pea / Cherry Split)
var _rear_shots_per_volley: int = 0
var _rear_range_cells: float = 9.0
var _rear_projectile_id: String = ""
var _rear_cooldown_timer: float = 0.0
var _rear_winding_up: bool = false
var _rear_windup_timer: float = 0.0
var _rear_volley_remaining: int = 0
var _rear_volley_timer: float = 0.0

var _sun_hit_counter: int = 0


func on_spawn() -> void:
	_shots_per_volley = maxi(1, _param_int("shots_per_volley", 1))
	_volley_interval = maxf(0.05, _param_float("volley_interval", 0.16))
	_range_cells = maxf(0.5, _param_float("range_cells", 9.0))
	_detect_lane_zombies = _param_bool("detect_lane_zombies", true)
	_secondary_projectile_id = _param_string("secondary_projectile_id", "")
	_secondary_chance = clampf(_param_float("secondary_chance", 0.0), 0.0, 1.0)
	_rear_shots_per_volley = maxi(0, _param_int("rear_shots_per_volley", 0))
	_rear_range_cells = maxf(0.5, _param_float("rear_range_cells", _range_cells))
	_rear_projectile_id = _param_string("rear_projectile_id", "")

	_cooldown_timer = 0.15
	_is_winding_up = false
	_windup_timer = 0.0
	_volley_remaining = 0
	_volley_timer = 0.0

	_rear_cooldown_timer = 0.15
	_rear_winding_up = false
	_rear_windup_timer = 0.0
	_rear_volley_remaining = 0
	_rear_volley_timer = 0.0

	_sun_hit_counter = 0


func on_sim_tick(delta: float) -> void:
	var plant: PlantEntity = entity as PlantEntity
	if plant == null or plant.is_dead or plant.plant_data == null or sim_context == null:
		return
	if plant.is_chomp_busy():
		_is_winding_up = false
		_windup_timer = 0.0
		_volley_remaining = 0
		_rear_winding_up = false
		_rear_windup_timer = 0.0
		_rear_volley_remaining = 0
		return
	var base_rate: float = plant.plant_data.attack_rate
	if base_rate <= 0.0 or plant.plant_data.projectile_id.is_empty():
		return

	_tick_forward_head(plant, delta)
	if _rear_shots_per_volley > 0:
		_tick_rear_head(plant, delta)


func _tick_forward_head(plant: PlantEntity, delta: float) -> void:
	_cooldown_timer = maxf(0.0, _cooldown_timer - delta)

	if _volley_remaining > 0:
		_volley_timer -= delta
		if _volley_timer <= 0.0:
			_fire_one_projectile(plant, 1.0, "")
			_volley_remaining -= 1
			_volley_timer = _volley_interval
		return

	if _is_winding_up:
		_windup_timer -= delta
		if _windup_timer <= 0.0:
			_is_winding_up = false
			_fire_one_projectile(plant, 1.0, "")
			if _shots_per_volley > 1:
				_volley_remaining = _shots_per_volley - 1
				_volley_timer = _volley_interval
		return

	if _cooldown_timer > 0.0:
		return

	var has_target: bool = true
	if _detect_lane_zombies:
		if _rear_shots_per_volley > 0:
			has_target = _has_bidirectional_target(plant, true, _range_cells)
		else:
			has_target = sim_context.has_target_in_range(
				plant.pos_cell, LaneSimulator.Faction.ALLY, _range_cells, 1.0
			)
	if not has_target:
		return

	var effective_rate: float = maxf(0.15, plant.get_effective_attack_rate())
	var desired_windup: float = ROLLING_NUT_WINDUP_SEC if (plant.plant_data.projectile_id == "rolling_nut" or plant.plant_data.projectile_id == "rolling_cherry_nut") else DEFAULT_WINDUP_SEC
	var windup: float = minf(desired_windup, effective_rate * 0.5)
	_is_winding_up = true
	_windup_timer = windup
	_cooldown_timer = effective_rate
	plant.play_shoot(effective_rate)


func _tick_rear_head(plant: PlantEntity, delta: float) -> void:
	_rear_cooldown_timer = maxf(0.0, _rear_cooldown_timer - delta)

	if _rear_volley_remaining > 0:
		_rear_volley_timer -= delta
		if _rear_volley_timer <= 0.0:
			_fire_one_projectile(plant, -1.0, _rear_projectile_id)
			_rear_volley_remaining -= 1
			_rear_volley_timer = _volley_interval
		return

	if _rear_winding_up:
		_rear_windup_timer -= delta
		if _rear_windup_timer <= 0.0:
			_rear_winding_up = false
			_fire_one_projectile(plant, -1.0, _rear_projectile_id)
			if _rear_shots_per_volley > 1:
				_rear_volley_remaining = _rear_shots_per_volley - 1
				_rear_volley_timer = _volley_interval
		return

	if _rear_cooldown_timer > 0.0:
		return

	var has_rear_target: bool = true
	if _detect_lane_zombies:
		has_rear_target = _has_bidirectional_target(plant, false, _rear_range_cells)
	if not has_rear_target:
		return

	var effective_rate: float = maxf(0.15, plant.get_effective_attack_rate())
	var windup: float = minf(DEFAULT_WINDUP_SEC, effective_rate * 0.5)
	_rear_winding_up = true
	_rear_windup_timer = windup
	_rear_cooldown_timer = effective_rate
	if not _is_winding_up:
		plant.play_shoot(effective_rate)


func _has_bidirectional_target(plant: PlantEntity, forward: bool, range_cells: float) -> bool:
	var units: Array[Dictionary] = sim_context.get_units_in_lane(plant.lane, LaneSimulator.Faction.HOSTILE)
	for u: Dictionary in units:
		var pos_raw: Variant = u.get("position", Vector2.INF)
		if not (pos_raw is Vector2):
			continue
		var ux: float = (pos_raw as Vector2).x
		if forward:
			var dx_fwd: float = ux - plant.pos_cell.x
			if dx_fwd >= -0.05 and dx_fwd <= range_cells:
				return true
		else:
			var dx_back: float = plant.pos_cell.x - ux
			if dx_back > 0.05 and dx_back <= range_cells:
				return true
	return false


func _fire_one_projectile(plant: PlantEntity, direction: float, explicit_proj_id: String) -> void:
	var proj_id: String = explicit_proj_id if not explicit_proj_id.is_empty() else plant.plant_data.projectile_id
	if direction > 0.0 and not _secondary_projectile_id.is_empty() and _secondary_chance > 0.0 and sim_context.randf_unit() < _secondary_chance:
		proj_id = _secondary_projectile_id
	var proj_data: ProjectileData = sim_context.get_projectile_data(proj_id)
	if proj_data == null:
		return
	var dir_sign: float = 1.0 if direction >= 0.0 else -1.0
	var muzzle_cell: Vector2 = Vector2(plant.pos_cell.x + 0.35 * dir_sign, plant.pos_cell.y)
	var vel_cell: Vector2 = Vector2(proj_data.speed_cells_per_sec * dir_sign, 0.0)
	sim_context.spawn_projectile(
		LaneSimulator.Faction.ALLY,
		proj_id,
		muzzle_cell,
		vel_cell,
		-1.0,
		plant.entity_id
	)
	if dir_sign > 0.0:
		plant.play_muzzle_flash()
	sim_context.request_sfx("shoot")


func on_projectile_hit_target(_target_sim_id: int, projectile_id: String, hit_world_pos: Vector2) -> void:
	if sim_context == null:
		return
	var proj_data: ProjectileData = sim_context.get_projectile_data(projectile_id)
	if proj_data == null or not proj_data.has_behavior("drop_sun_on_hit"):
		return
	var hits_required_raw: Variant = proj_data.get_behavior_param("drop_sun_on_hit", "hits_required", 3)
	var hits_required: int = 3
	if hits_required_raw is int:
		var hi: int = hits_required_raw
		hits_required = maxi(1, hi)
	elif hits_required_raw is float:
		var hf: float = hits_required_raw
		hits_required = maxi(1, int(hf))
	var sun_amt_raw: Variant = proj_data.get_behavior_param("drop_sun_on_hit", "sun_amount", 5)
	var sun_amount: int = 5
	if sun_amt_raw is int:
		var si: int = sun_amt_raw
		sun_amount = si
	elif sun_amt_raw is float:
		var sf: float = sun_amt_raw
		sun_amount = int(sf)
	var chance_raw: Variant = proj_data.get_behavior_param("drop_sun_on_hit", "chance", 1.0)
	var chance: float = 1.0
	if chance_raw is float:
		var cf: float = chance_raw
		chance = cf
	elif chance_raw is int:
		var ci: int = chance_raw
		chance = float(ci)

	_sun_hit_counter += 1
	if _sun_hit_counter >= hits_required:
		_sun_hit_counter = 0
		if chance >= 1.0 or randf() <= chance:
			sim_context.spawn_sun(sun_amount, hit_world_pos, false)
			sim_context.request_sfx("sun_spawn")


func get_sun_hit_counter() -> int:
	return _sun_hit_counter
