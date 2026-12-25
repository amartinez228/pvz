class_name ZombieVaultBehavior
extends EntityBehavior

## Pole Vaulting Zombie leap over the first plant encountered:
## sprints at 0.3037 cells/s, vaults 1.691 cells over 1.75s, then slows by vault_speed_mult (0.2612).

const VAULT_DURATION_SEC: float = 1.75
const VAULT_DISTANCE_CELLS: float = 1.691

var _vault_speed_mult: float = 0.2612
var _can_vault_tall: bool = false
var _has_vaulted: bool = false
var _is_vaulting: bool = false
var _vault_elapsed: float = 0.0
var _vault_start_x: float = 0.0
var _vault_end_x: float = 0.0


func on_spawn() -> void:
	_vault_speed_mult = clampf(_param_float("vault_speed_mult", 0.2612), 0.05, 2.0)
	_can_vault_tall = _param_bool("can_vault_tall", false)
	_has_vaulted = false
	_is_vaulting = false
	_vault_elapsed = 0.0


func has_vaulted() -> bool:
	return _has_vaulted


func on_sim_tick(delta: float) -> void:
	var zombie: ZombieEntity = entity as ZombieEntity
	if zombie == null or zombie.is_dead or sim_context == null or sim_context.simulator == null:
		return

	if _is_vaulting:
		_vault_elapsed += delta
		var t: float = clampf(_vault_elapsed / VAULT_DURATION_SEC, 0.0, 1.0)
		var new_x: float = lerpf(_vault_start_x, _vault_end_x, t)
		var new_pos: Vector2 = Vector2(new_x, float(zombie.lane))
		sim_context.simulator.set_unit_position(zombie.entity_id, new_pos)
		zombie.pos_cell = new_pos
		if t >= 1.0:
			_finish_vault(zombie)
		return

	if _has_vaulted:
		return

	# Check if we reached or are about to collide with a plant in our lane.
	var blocker_id: int = sim_context.get_unit_blocker_id(zombie.entity_id)
	if blocker_id == -1:
		blocker_id = sim_context.simulator.get_nearest_target_id(
			zombie.pos_cell, LaneSimulator.Faction.HOSTILE, 0.65, -1.0
		)
	if blocker_id == -1:
		return

	var plant_node: Node = sim_context.get_plant_by_sim_id(blocker_id)
	var plant: PlantEntity = plant_node as PlantEntity
	if plant == null or plant.is_dead:
		return

	if not _can_vault_tall and plant.plant_data != null and plant.plant_data.has_tag("tall"):
		# Blocked by a tall nut; pole breaks and zombie walks slowly into eating it.
		_has_vaulted = true
		zombie.apply_base_speed_multiplier(_vault_speed_mult)
		return

	_start_vault(zombie, plant)


func _start_vault(zombie: ZombieEntity, target_plant: PlantEntity) -> void:
	_has_vaulted = true
	_is_vaulting = true
	_vault_elapsed = 0.0
	_vault_start_x = zombie.pos_cell.x
	# Clear the vaulted plant while clamping against any second plant immediately behind it
	# so Polevaulter never skips two adjacent plants in a single leap.
	var desired_land_x: float = minf(_vault_start_x - VAULT_DISTANCE_CELLS, target_plant.pos_cell.x - 0.58)
	var next_plant_floor_x: float = -INF
	var allies_in_lane: Array[Dictionary] = sim_context.get_units_in_lane(zombie.lane, LaneSimulator.Faction.ALLY)
	for u: Dictionary in allies_in_lane:
		var uid_raw: Variant = u.get("id", -1)
		if uid_raw is int and uid_raw == target_plant.entity_id:
			continue
		var pos_raw: Variant = u.get("position", Vector2.INF)
		if not (pos_raw is Vector2):
			continue
		var p_pos: Vector2 = pos_raw
		if p_pos.x < target_plant.pos_cell.x - 0.1:
			var p_rad: float = 0.28
			var rad_raw: Variant = u.get("radius", 0.28)
			if rad_raw is float:
				var rf: float = rad_raw
				p_rad = rf
			var stop_x: float = p_pos.x + p_rad + 0.26 + 0.04
			if stop_x > next_plant_floor_x:
				next_plant_floor_x = stop_x
	if is_finite(next_plant_floor_x):
		desired_land_x = maxf(desired_land_x, next_plant_floor_x)
	_vault_end_x = maxf(-0.9, desired_land_x)
	zombie.is_vaulting = true
	zombie.set_eating(false)
	sim_context.simulator.set_unit_blocking(zombie.entity_id, false, false)
	sim_context.simulator.set_unit_speed(zombie.entity_id, 0.0)
	zombie.play_vault(VAULT_DURATION_SEC)
	sim_context.request_sfx("vault")


func _finish_vault(zombie: ZombieEntity) -> void:
	_is_vaulting = false
	zombie.is_vaulting = false
	sim_context.simulator.set_unit_blocking(zombie.entity_id, true, true)
	zombie.apply_base_speed_multiplier(_vault_speed_mult)
	zombie.set_walking(true, zombie.get_effective_move_speed_scale())
