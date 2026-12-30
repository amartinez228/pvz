class_name SimContext
extends RefCounted

## Strictly typed service bridge handed to EntityBehavior components so behaviors
## never depend directly on scene paths or mutate LawnController internals unsafely.

var simulator: LaneSimulator = null
var grid: LawnGrid = null

var spawn_projectile_cb: Callable = Callable()
var spawn_sun_cb: Callable = Callable()
var trigger_explosion_cb: Callable = Callable()
var apply_direct_damage_cb: Callable = Callable()
var heal_plant_cb: Callable = Callable()
var remove_plant_cb: Callable = Callable()
var spawn_free_plant_cb: Callable = Callable()
var spawn_zombie_at_cb: Callable = Callable()
var get_plant_by_sim_id_cb: Callable = Callable()
var get_zombie_by_sim_id_cb: Callable = Callable()
var request_sfx_cb: Callable = Callable()
var spawn_vfx_cb: Callable = Callable()
var cell_to_world_cb: Callable = Callable()
var apply_slow_to_zombie_cb: Callable = Callable()
var get_projectile_data_cb: Callable = Callable()
var randf_cb: Callable = Callable()
var devour_zombie_cb: Callable = Callable()


func spawn_projectile(
	faction: int,
	projectile_id: String,
	pos_cell: Vector2,
	vel_cell: Vector2,
	damage_override: float = -1.0,
	source_unit_id: int = -1
) -> int:
	if not spawn_projectile_cb.is_valid():
		return -1
	var raw: Variant = spawn_projectile_cb.call(
		faction, projectile_id, pos_cell, vel_cell, damage_override, source_unit_id
	)
	if raw is int:
		return raw
	return -1


func spawn_sun(amount: int, world_pos: Vector2, from_sky: bool = false) -> void:
	if spawn_sun_cb.is_valid() and amount > 0:
		spawn_sun_cb.call(amount, world_pos, from_sky)


func trigger_explosion(
	source_node: Node,
	center_cell: Vector2,
	target_faction: int,
	damage: float,
	radius_cells: float,
	lane_span: int,
	is_box_chebyshev: bool,
	damage_type: String = "explode",
	is_ash: bool = false,
	is_sun_bomb: bool = false
) -> Dictionary:
	if not trigger_explosion_cb.is_valid():
		return {"hit_ids": [], "killed_ids": []}
	var raw: Variant = trigger_explosion_cb.call(
		source_node,
		center_cell,
		target_faction,
		damage,
		radius_cells,
		lane_span,
		is_box_chebyshev,
		damage_type,
		is_ash,
		is_sun_bomb
	)
	if raw is Dictionary:
		return raw
	return {"hit_ids": [], "killed_ids": []}


func apply_direct_damage(
	target_sim_id: int,
	amount: float,
	damage_type: String = "normal",
	source_sim_id: int = -1,
	bypass_second_armor: bool = false,
	is_ash: bool = false
) -> Dictionary:
	if not apply_direct_damage_cb.is_valid():
		return {"hit": false, "killed": false, "cancelled": false}
	var raw: Variant = apply_direct_damage_cb.call(
		target_sim_id, amount, damage_type, source_sim_id, bypass_second_armor, is_ash
	)
	if raw is Dictionary:
		return raw
	return {"hit": false, "killed": false, "cancelled": false}


func heal_plant(plant_sim_id: int, amount: float) -> float:
	if not heal_plant_cb.is_valid() or amount <= 0.0:
		return 0.0
	var raw: Variant = heal_plant_cb.call(plant_sim_id, amount)
	if raw is float:
		var fv: float = raw
		return fv
	if raw is int:
		var iv: int = raw
		return float(iv)
	return 0.0


func remove_plant(plant_sim_id: int, reason: String) -> void:
	if remove_plant_cb.is_valid():
		remove_plant_cb.call(plant_sim_id, reason)


func spawn_free_plant(plant_id: String, lane: int, col: int, override_arm_time: float = -1.0) -> Node:
	if not spawn_free_plant_cb.is_valid():
		return null
	var raw: Variant = spawn_free_plant_cb.call(plant_id, lane, col, override_arm_time)
	if raw is Node:
		return raw
	return null


func spawn_zombie_at(zombie_id: String, lane: int, x_cell: float, wave_index: int = 0) -> Node:
	if not spawn_zombie_at_cb.is_valid():
		return null
	var raw: Variant = spawn_zombie_at_cb.call(zombie_id, lane, x_cell, wave_index)
	if raw is Node:
		return raw
	return null


func get_plant_by_sim_id(sim_id: int) -> Node:
	if not get_plant_by_sim_id_cb.is_valid():
		return null
	var raw: Variant = get_plant_by_sim_id_cb.call(sim_id)
	if raw is Node:
		return raw
	return null


func get_zombie_by_sim_id(sim_id: int) -> Node:
	if not get_zombie_by_sim_id_cb.is_valid():
		return null
	var raw: Variant = get_zombie_by_sim_id_cb.call(sim_id)
	if raw is Node:
		return raw
	return null


func request_sfx(sfx_name: String) -> void:
	if request_sfx_cb.is_valid():
		request_sfx_cb.call(sfx_name)


func spawn_vfx(scene_path: String, world_pos: Vector2) -> void:
	if spawn_vfx_cb.is_valid() and not scene_path.is_empty():
		spawn_vfx_cb.call(scene_path, world_pos)


func cell_to_world(cell_pos: Vector2) -> Vector2:
	if cell_to_world_cb.is_valid():
		var raw: Variant = cell_to_world_cb.call(cell_pos)
		if raw is Vector2:
			return raw
	if grid != null:
		return grid.continuous_cell_to_world(cell_pos)
	return cell_pos


func apply_slow_to_zombie(zombie_sim_id: int, slow_factor: float, duration: float) -> void:
	if apply_slow_to_zombie_cb.is_valid():
		apply_slow_to_zombie_cb.call(zombie_sim_id, slow_factor, duration)


func get_projectile_data(projectile_id: String) -> ProjectileData:
	if not get_projectile_data_cb.is_valid() or projectile_id.is_empty():
		return null
	var raw: Variant = get_projectile_data_cb.call(projectile_id)
	if raw is ProjectileData:
		return raw as ProjectileData
	return null


func has_target_in_range(origin: Vector2, faction: int, range_cells: float, direction: float = 1.0) -> bool:
	if simulator == null:
		return false
	return simulator.has_target_in_range(origin, faction, range_cells, direction)


func get_nearest_target_distance(origin: Vector2, faction: int, direction: float = 1.0) -> float:
	if simulator == null:
		return INF
	return simulator.get_nearest_target_distance(origin, faction, direction)


func get_unit_blocker_id(sim_id: int) -> int:
	if simulator == null:
		return -1
	return simulator.get_unit_blocker_id(sim_id)


func get_units_in_lane(lane: int, faction: int = -1) -> Array[Dictionary]:
	if simulator == null:
		return []
	return simulator.get_units_in_lane(lane, faction)


func randf_unit() -> float:
	if randf_cb.is_valid():
		var raw: Variant = randf_cb.call()
		if raw is float:
			var fv: float = raw
			return fv
	return randf()


func devour_zombie(zombie_sim_id: int, source_plant_sim_id: int = -1) -> bool:
	if not devour_zombie_cb.is_valid() or zombie_sim_id < 0:
		return false
	var raw: Variant = devour_zombie_cb.call(zombie_sim_id, source_plant_sim_id)
	return raw == true
