class_name PlantChompBehavior
extends EntityBehavior

## Authentic PvZ Fusion Chomper 3-state devour machine (READY -> BITING -> CHEWING)
## with modular variant hooks for all 8 Day Chompers:
##   - Base Chomper, Pea Chomper (chew spit), Nut Chomper (devour heal),
##     Super Chomper (armor + heal + piercing chew bolt), Sun Chomper (devour + chew sun),
##     Potato Chomper (1x1 devour blast), Cherry Chomper (3x3 1800 cherry blast),
##     Ultimate Chomper (elite devour up to 4500 HP + fiery cherry blast + heal + chew bolt).

enum State {
	READY = 0,
	BITING = 1,
	CHEWING = 2,
}

var _state: int = State.READY
var _state_timer: float = 0.0
var _bite_cooldown: float = 0.0
var _target_sim_id: int = -1
var _chew_spit_timer: float = 0.0
var _chew_sun_timer: float = 0.0

var _range_cells: float = 1.65
var _bite_windup_sec: float = 0.40
var _chew_duration_sec: float = 15.0
var _max_swallow_total_hp: float = 1600.0
var _can_devour_elite: bool = false
var _elite_bite_damage: float = 150.0
var _elite_bite_cooldown_sec: float = 2.5
var _heal_on_devour: float = 0.0
var _sun_on_devour: int = 0
var _explode_damage_on_devour: float = 0.0
var _explode_radius_cells: float = 1.5
var _explode_lane_span: int = 1
var _explode_is_cherry: bool = false
var _chew_spit_projectile_id: String = ""
var _chew_spit_rate_sec: float = 1.5
var _chew_sun_amount: int = 0
var _chew_sun_interval_sec: float = 7.5


func on_spawn() -> void:
	_range_cells = maxf(0.6, _param_float("range_cells", 1.65))
	_bite_windup_sec = maxf(0.05, _param_float("bite_windup_sec", 0.40))
	_chew_duration_sec = maxf(0.0, _param_float("chew_duration_sec", 15.0))
	_max_swallow_total_hp = maxf(100.0, _param_float("max_swallow_total_hp", 1600.0))
	_can_devour_elite = _param_bool("can_devour_elite", false)
	_elite_bite_damage = maxf(10.0, _param_float("elite_bite_damage", 150.0))
	_elite_bite_cooldown_sec = maxf(0.4, _param_float("elite_bite_cooldown_sec", 2.5))
	_heal_on_devour = maxf(0.0, _param_float("heal_on_devour", 0.0))
	_sun_on_devour = maxi(0, _param_int("sun_on_devour", 0))
	_explode_damage_on_devour = maxf(0.0, _param_float("explode_damage_on_devour", 0.0))
	_explode_radius_cells = maxf(0.5, _param_float("explode_radius_cells", 1.5))
	_explode_lane_span = maxi(0, _param_int("explode_lane_span", 1))
	_explode_is_cherry = _param_bool("explode_is_cherry", false)
	_chew_spit_projectile_id = _param_string("chew_spit_projectile_id", "")
	_chew_spit_rate_sec = maxf(0.25, _param_float("chew_spit_rate_sec", 1.5))
	_chew_sun_amount = maxi(0, _param_int("chew_sun_amount", 0))
	_chew_sun_interval_sec = maxf(1.0, _param_float("chew_sun_interval_sec", 7.5))

	_state = State.READY
	_state_timer = 0.0
	_bite_cooldown = 0.10
	_target_sim_id = -1
	_chew_spit_timer = 0.0
	_chew_sun_timer = 0.0


func is_chewing() -> bool:
	return _state == State.CHEWING


func is_busy() -> bool:
	return _state == State.BITING or _state == State.CHEWING


func get_state() -> int:
	return _state


func finish_chewing_immediately() -> void:
	if _state != State.CHEWING:
		return
	_state = State.READY
	_state_timer = 0.0
	_bite_cooldown = 0.0
	var plant: PlantEntity = entity as PlantEntity
	if plant != null and not plant.is_dead:
		plant.set_chewing(false)
		plant.play_chomp_swallow()


func reset_for_super() -> void:
	var was_chewing: bool = (_state == State.CHEWING)
	_state = State.READY
	_state_timer = 0.0
	_bite_cooldown = 0.0
	_target_sim_id = -1
	_chew_spit_timer = 0.0
	_chew_sun_timer = 0.0
	var plant: PlantEntity = entity as PlantEntity
	if plant != null and not plant.is_dead and was_chewing:
		plant.set_chewing(false)


func on_sim_tick(delta: float) -> void:
	var plant: PlantEntity = entity as PlantEntity
	if plant == null or plant.is_dead or sim_context == null or sim_context.simulator == null:
		return

	match _state:
		State.READY:
			_tick_ready(plant, delta)
		State.BITING:
			_tick_biting(plant, delta)
		State.CHEWING:
			_tick_chewing(plant, delta)


func _tick_ready(plant: PlantEntity, delta: float) -> void:
	if _bite_cooldown > 0.0:
		_bite_cooldown = maxf(0.0, _bite_cooldown - delta)
		return
	var target_id: int = sim_context.simulator.get_nearest_target_id(
		plant.pos_cell, LaneSimulator.Faction.ALLY, _range_cells, 1.0
	)
	if target_id == -1:
		return
	_target_sim_id = target_id
	_state = State.BITING
	_state_timer = _bite_windup_sec
	plant.play_chomp_bite()
	sim_context.request_sfx("bite")


func _tick_biting(plant: PlantEntity, delta: float) -> void:
	_state_timer -= delta
	if _state_timer > 0.0:
		return

	var target: ZombieEntity = _resolve_valid_bite_target(plant)
	_target_sim_id = -1
	if target == null:
		_state = State.READY
		_bite_cooldown = 0.25
		return

	var total_hp: float = target.current_hp + target.armor_hp + target.second_armor_hp
	var is_elite: bool = (target.zombie_data != null and target.zombie_data.has_tag("elite"))
	var can_swallow: bool = (not is_elite or _can_devour_elite) and total_hp <= _max_swallow_total_hp

	if can_swallow:
		var devour_cell: Vector2 = target.pos_cell
		var devoured: bool = sim_context.devour_zombie(target.entity_id, plant.entity_id)
		if plant.is_dead or not is_instance_valid(plant):
			return
		if devoured:
			_apply_devour_hooks(plant, devour_cell, true)
			if plant.is_dead or not is_instance_valid(plant):
				return
			if _chew_duration_sec > 0.0:
				_state = State.CHEWING
				_state_timer = _chew_duration_sec
				_chew_spit_timer = _chew_spit_rate_sec * 0.5
				_chew_sun_timer = _chew_sun_interval_sec
				plant.set_chewing(true)
			else:
				_state = State.READY
				_bite_cooldown = _elite_bite_cooldown_sec
				plant.play_chomp_swallow()
			return

	# Target is elite or exceeds swallow HP cap -> deal heavy armor-piercing bite!
	var bite_dmg_type: String = "cherry_explode" if _explode_is_cherry else "chomp_bite"
	var bite_cell: Vector2 = target.pos_cell
	sim_context.apply_direct_damage(target.entity_id, _elite_bite_damage, bite_dmg_type, plant.entity_id, true, false)
	if plant.is_dead or not is_instance_valid(plant):
		return
	_apply_devour_hooks(plant, bite_cell, false)
	if plant.is_dead or not is_instance_valid(plant):
		return
	_state = State.READY
	_bite_cooldown = _elite_bite_cooldown_sec


func _tick_chewing(plant: PlantEntity, delta: float) -> void:
	_state_timer -= delta

	# Variant hook: Spit projectiles while chewing (Pea Chomper / Super Chomper / Ultimate Chomper)
	if not _chew_spit_projectile_id.is_empty():
		_chew_spit_timer -= delta
		if _chew_spit_timer <= 0.0:
			if sim_context.has_target_in_range(plant.pos_cell, LaneSimulator.Faction.ALLY, 9.0, 1.0):
				var pdata: ProjectileData = sim_context.get_projectile_data(_chew_spit_projectile_id)
				if pdata != null:
					var muzzle_cell: Vector2 = Vector2(plant.pos_cell.x + 0.35, plant.pos_cell.y)
					var vel_cell: Vector2 = Vector2(pdata.speed_cells_per_sec, 0.0)
					sim_context.spawn_projectile(
						LaneSimulator.Faction.ALLY,
						_chew_spit_projectile_id,
						muzzle_cell,
						vel_cell,
						-1.0,
						plant.entity_id
					)
					plant.play_muzzle_flash()
					sim_context.request_sfx("shoot")
					_chew_spit_timer = _chew_spit_rate_sec
			else:
				_chew_spit_timer = 0.25

	# Variant hook: Generate sun while chewing (Sun Chomper)
	if _chew_sun_amount > 0:
		_chew_sun_timer -= delta
		if _chew_sun_timer <= 0.0:
			_chew_sun_timer = _chew_sun_interval_sec
			sim_context.spawn_sun(_chew_sun_amount, sim_context.cell_to_world(plant.pos_cell), false)
			plant.play_produce_sun()
			sim_context.request_sfx("sun_spawn")

	if _state_timer <= 0.0:
		_state = State.READY
		_bite_cooldown = 0.25
		plant.set_chewing(false)
		plant.play_chomp_swallow()


func _is_valid_bite_target(plant: PlantEntity, cand: ZombieEntity) -> bool:
	if cand == null or cand.is_dead or not is_instance_valid(cand):
		return false
	if cand.lane != plant.lane:
		return false
	var dx: float = cand.pos_cell.x - plant.pos_cell.x
	return dx >= -0.35 and dx <= _range_cells + 0.15


func _resolve_valid_bite_target(plant: PlantEntity) -> ZombieEntity:
	if _target_sim_id >= 0:
		var cand: ZombieEntity = sim_context.get_zombie_by_sim_id(_target_sim_id) as ZombieEntity
		if _is_valid_bite_target(plant, cand):
			return cand
	var fallback_id: int = sim_context.simulator.get_nearest_target_id(
		plant.pos_cell, LaneSimulator.Faction.ALLY, _range_cells, 1.0
	)
	if fallback_id == -1:
		return null
	var fb: ZombieEntity = sim_context.get_zombie_by_sim_id(fallback_id) as ZombieEntity
	if _is_valid_bite_target(plant, fb):
		return fb
	return null


func _apply_devour_hooks(plant: PlantEntity, impact_cell: Vector2, was_swallowed: bool) -> void:
	if _heal_on_devour > 0.0:
		var heal_amt: float = _heal_on_devour if was_swallowed else (_heal_on_devour * 0.5)
		sim_context.heal_plant(plant.entity_id, heal_amt)

	if was_swallowed and _sun_on_devour > 0:
		sim_context.spawn_sun(_sun_on_devour, sim_context.cell_to_world(plant.pos_cell), false)
		plant.play_produce_sun()
		sim_context.request_sfx("sun_spawn")

	if _explode_damage_on_devour > 0.0:
		var dmg_type: String = "cherry_explode" if _explode_is_cherry else "explode"
		var is_box: bool = (_explode_lane_span >= 1)
		sim_context.trigger_explosion(
			plant,
			impact_cell,
			LaneSimulator.Faction.HOSTILE,
			_explode_damage_on_devour,
			_explode_radius_cells,
			_explode_lane_span,
			is_box,
			dmg_type,
			_explode_is_cherry,
			false
		)
