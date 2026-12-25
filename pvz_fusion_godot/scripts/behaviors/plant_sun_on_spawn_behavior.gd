class_name PlantSunOnSpawnBehavior
extends EntityBehavior

## Spawns an immediate sun refund orb when this hybrid plant spawns (Pea-Mine +50, Sun-Mine +25).

var _sun_amount: int = 25


func on_spawn() -> void:
	_sun_amount = maxi(0, _param_int("sun_amount", 25))
	var plant: PlantEntity = entity as PlantEntity
	if plant == null or sim_context == null or _sun_amount <= 0:
		return
	var world_pos: Vector2 = sim_context.cell_to_world(plant.pos_cell)
	sim_context.spawn_sun(_sun_amount, world_pos + Vector2(0.0, -32.0), false)
	sim_context.request_sfx("sun_spawn")
