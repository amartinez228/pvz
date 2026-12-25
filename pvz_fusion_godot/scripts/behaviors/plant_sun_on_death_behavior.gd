class_name PlantSunOnDeathBehavior
extends EntityBehavior

## Drops collectible sun on combat death ("killed") or combat detonation ("detonated").
## Never triggers on "fused" or "shoveled" removals. Used by Sun-Nut (+50) and Sun-Mine (+50).

var _sun_amount: int = 50


func on_spawn() -> void:
	_sun_amount = maxi(0, _param_int("sun_amount", 50))


func on_death(reason: String) -> void:
	if reason != "killed" and reason != "detonated":
		return
	var plant: PlantEntity = entity as PlantEntity
	if plant == null or sim_context == null or _sun_amount <= 0:
		return
	var world_pos: Vector2 = sim_context.cell_to_world(plant.pos_cell)
	sim_context.spawn_sun(_sun_amount, world_pos + Vector2(0.0, -24.0), false)
	sim_context.request_sfx("sun_spawn")
