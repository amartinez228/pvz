class_name PlantProduceSunBehavior
extends EntityBehavior

## Periodically spawns collectible sun orbs for producer plants (Sunflower, Sun-Pea,
## Sun-Nut, Sun-Mine) using intervals from PlantData.behavior_params["produce_sun"].

var _timer: float = 5.5
var _sun_amount: int = 25
var _produce_interval: float = 25.0
var _burst_count: int = 1


func on_spawn() -> void:
	_sun_amount = maxi(1, _param_int("sun_amount", 25))
	_produce_interval = maxf(0.5, _param_float("produce_interval", 25.0))
	_timer = maxf(0.1, _param_float("initial_delay", 5.5))
	_burst_count = maxi(1, _param_int("burst_count", 1))


func on_sim_tick(delta: float) -> void:
	var plant: PlantEntity = entity as PlantEntity
	if plant == null or plant.is_dead or sim_context == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer += _produce_interval
		var world_pos: Vector2 = sim_context.cell_to_world(plant.pos_cell)
		for i: int in range(_burst_count):
			var offset: Vector2 = Vector2(float(i) * 18.0 - float(_burst_count - 1) * 9.0, -24.0)
			sim_context.spawn_sun(_sun_amount, world_pos + offset, false)
		plant.play_produce_sun()
		sim_context.request_sfx("sun_spawn")
