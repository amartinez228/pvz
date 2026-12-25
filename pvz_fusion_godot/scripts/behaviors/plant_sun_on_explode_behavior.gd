class_name PlantSunOnExplodeBehavior
extends EntityBehavior

## Grants collectible sun per zombie struck by an explosion (Sun-Bomb: +25 sun per zombie hit).

var _sun_amount: int = 25
var _bonus_per_kill: int = 0


func on_spawn() -> void:
	_sun_amount = maxi(0, _param_int("sun_amount", 25))
	_bonus_per_kill = maxi(0, _param_int("bonus_per_kill", 0))


func on_explosion_resolved(hit_target_ids: Array[int], killed_target_ids: Array[int]) -> void:
	var plant: PlantEntity = entity as PlantEntity
	if plant == null or sim_context == null:
		return
	var total_sun: int = hit_target_ids.size() * _sun_amount + killed_target_ids.size() * _bonus_per_kill
	if total_sun <= 0:
		return
	var center_world: Vector2 = sim_context.cell_to_world(plant.pos_cell)
	# Spawn distinct crisp sun orbs up to 8, bundling any remainder into the final orb so total sun is exact.
	var orb_count: int = mini(maxi(1, hit_target_ids.size()), 8)
	var base_val: int = _sun_amount if _sun_amount > 0 else total_sun
	if orb_count * base_val > total_sun:
		orb_count = 1
	var distributed: int = 0
	for i: int in range(orb_count):
		var value: int = base_val if i < orb_count - 1 else (total_sun - distributed)
		if value <= 0:
			continue
		distributed += value
		var angle: float = TAU * float(i) / float(maxi(1, orb_count))
		var offset: Vector2 = Vector2(cos(angle) * 34.0, sin(angle) * 24.0 - 20.0)
		sim_context.spawn_sun(value, center_world + offset, false)
	sim_context.request_sfx("sun_spawn")
