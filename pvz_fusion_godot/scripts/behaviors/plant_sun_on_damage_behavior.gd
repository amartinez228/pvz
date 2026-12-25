class_name PlantSunOnDamageBehavior
extends EntityBehavior

## Drops collectible sun orbs when a defensive producer crosses damage stages
## (Sun-Nut: +25 sun at 2/3 HP and 1/3 HP) or optional hp_step intervals.

var _sun_amount: int = 25
var _stage_ratios: Array[float] = []
var _triggered: Array[bool] = []
var _hp_step: float = 0.0
var _accumulated_damage: float = 0.0
var _cooldown: float = 0.0
var _cooldown_timer: float = 0.0


func on_spawn() -> void:
	_sun_amount = maxi(1, _param_int("sun_amount", 25))
	_stage_ratios = _param_float_array("stage_ratios", [])
	_hp_step = maxf(0.0, _param_float("hp_step", 0.0))
	_cooldown = maxf(0.0, _param_float("cooldown", 0.0))
	_cooldown_timer = 0.0
	_accumulated_damage = 0.0
	_triggered.resize(_stage_ratios.size())
	_triggered.fill(false)


func on_sim_tick(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)


func on_damaged(amount: float, _damage_type: String) -> void:
	var plant: PlantEntity = entity as PlantEntity
	if plant == null or plant.is_dead or plant.max_hp <= 0.0 or sim_context == null:
		return
	var world_pos: Vector2 = sim_context.cell_to_world(plant.pos_cell)
	if not _stage_ratios.is_empty():
		var ratio: float = plant.current_hp / plant.max_hp
		for i: int in range(_stage_ratios.size()):
			if not _triggered[i] and ratio <= _stage_ratios[i]:
				_triggered[i] = true
				sim_context.spawn_sun(_sun_amount, world_pos + Vector2(0.0, -24.0), false)
				sim_context.request_sfx("sun_spawn")
	elif _hp_step > 0.0 and _cooldown_timer <= 0.0:
		_accumulated_damage += amount
		while _accumulated_damage >= _hp_step:
			_accumulated_damage -= _hp_step
			sim_context.spawn_sun(_sun_amount, world_pos + Vector2(0.0, -24.0), false)
			sim_context.request_sfx("sun_spawn")
			if _cooldown > 0.0:
				_cooldown_timer = _cooldown
				break
