class_name PlantArmedLandmineBehavior
extends EntityBehavior

## Landmine arming and proximity detonation (Potato Mine, Sun-Mine, Cherry-Mine).
## Supports arm timer transfer for preserve_arm_timer (Sun-Mine fusion) and custom
## fast arm times (Cherry-Mine spawning 5.0s Potato Mines).

const RISE_DURATION_SEC: float = 0.8333

var _arm_timer: float = 15.0
var _rise_timer: float = 0.0
var _is_rising: bool = false
var _is_armed: bool = false
var _detonated: bool = false
var _explosion_radius_cells: float = 0.74
var _explosion_damage: float = 1800.0
var _trigger_radius_cells: float = 0.5


func on_spawn() -> void:
	_arm_timer = maxf(0.0, _param_float("arm_time", 15.0))
	_explosion_radius_cells = maxf(0.25, _param_float("explosion_radius_cells", 0.74))
	_explosion_damage = maxf(1.0, _param_float("explosion_damage", 1800.0))
	_trigger_radius_cells = maxf(0.2, _param_float("trigger_radius_cells", 0.5))
	_detonated = false
	if _arm_timer <= 0.0:
		_is_armed = true
		_is_rising = false
		_rise_timer = 0.0
	else:
		_is_armed = false
		_is_rising = false
		_rise_timer = 0.0
	var plant: PlantEntity = entity as PlantEntity
	if plant != null:
		plant.set_armed(_is_armed)


## Sets total remaining time (including rise animation) until armed.
## Used by preserve_arm_timer fusion event and cherry_mine's 5.0s minefield spawner.
func set_remaining_arm_time(total_seconds: float) -> void:
	var clamped_total: float = maxf(0.0, total_seconds)
	if clamped_total <= 0.0:
		_arm_timer = 0.0
		_rise_timer = 0.0
		_is_rising = false
		_is_armed = true
	elif clamped_total <= RISE_DURATION_SEC:
		_arm_timer = 0.0
		_rise_timer = clamped_total
		_is_rising = true
		_is_armed = false
	else:
		_arm_timer = clamped_total - RISE_DURATION_SEC
		_rise_timer = 0.0
		_is_rising = false
		_is_armed = false
	var plant: PlantEntity = entity as PlantEntity
	if plant != null:
		plant.set_armed(_is_armed)


func get_remaining_arm_time() -> float:
	if _is_armed:
		return 0.0
	if _is_rising:
		return _rise_timer
	return _arm_timer + RISE_DURATION_SEC


func is_armed() -> bool:
	return _is_armed


func on_sim_tick(delta: float) -> void:
	var plant: PlantEntity = entity as PlantEntity
	if plant == null or plant.is_dead or _detonated or sim_context == null:
		return

	if not _is_armed:
		if not _is_rising:
			_arm_timer -= delta
			if _arm_timer <= 0.0:
				_is_rising = true
				_rise_timer = RISE_DURATION_SEC
				plant.play_plant_pop()
		else:
			_rise_timer -= delta
			if _rise_timer <= 0.0:
				_is_rising = false
				_is_armed = true
				plant.set_armed(true)
				sim_context.request_sfx("plant")
		return

	var enemies: Array[Dictionary] = sim_context.get_units_in_lane(plant.lane, LaneSimulator.Faction.HOSTILE)
	var triggered: bool = false
	for u: Dictionary in enemies:
		var pos_raw: Variant = u.get("position", Vector2.INF)
		var rad_raw: Variant = u.get("radius", 0.25)
		if pos_raw is Vector2:
			var z_pos: Vector2 = pos_raw
			var z_rad: float = 0.25
			if rad_raw is float:
				var rf: float = rad_raw
				z_rad = rf
			if absf(z_pos.x - plant.pos_cell.x) <= _trigger_radius_cells + z_rad:
				triggered = true
				break

	if triggered:
		_detonate(plant)


func _detonate(plant: PlantEntity) -> void:
	_detonated = true
	var lane_span: int = 1 if _explosion_radius_cells >= 0.99 else 0
	var is_cherry: bool = plant.plant_data != null and plant.plant_data.has_tag("cherry")
	var dmg_type: String = "cherry_explode" if is_cherry else "potato_explode"
	var res: Dictionary = sim_context.trigger_explosion(
		plant,
		plant.pos_cell,
		LaneSimulator.Faction.HOSTILE,
		_explosion_damage,
		_explosion_radius_cells,
		lane_span,
		false,
		dmg_type,
		is_cherry,
		false
	)
	var hit_ids: Array[int] = _extract_int_array(res.get("hit_ids", []))
	var killed_ids: Array[int] = _extract_int_array(res.get("killed_ids", []))
	# Free this cell before spawn_mines_on_explode runs so center tile can also receive a fast mine.
	sim_context.remove_plant(plant.entity_id, "detonated")
	plant.notify_explosion_resolved(hit_ids, killed_ids)


static func _extract_int_array(raw: Variant) -> Array[int]:
	var out: Array[int] = []
	if raw is Array:
		var arr: Array = raw
		for i: int in range(arr.size()):
			var v: Variant = arr[i]
			if v is int:
				out.append(v)
	return out
