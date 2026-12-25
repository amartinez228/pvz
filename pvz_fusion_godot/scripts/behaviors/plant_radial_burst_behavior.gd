class_name PlantRadialBurstBehavior
extends EntityBehavior

## Fires a 360-degree radial ring of angled projectiles upon combat death
## (Pea-Mine: 36 potato_pea projectiles sweeping across all lanes).

var _projectile_id: String = "potato_pea"
var _projectile_count: int = 36


func on_spawn() -> void:
	_projectile_id = _param_string("projectile_id", "potato_pea")
	_projectile_count = maxi(1, _param_int("projectile_count", 36))


func on_death(reason: String) -> void:
	if reason != "killed" and reason != "detonated":
		return
	var plant: PlantEntity = entity as PlantEntity
	if plant == null or sim_context == null or _projectile_id.is_empty():
		return
	var proj_data: ProjectileData = sim_context.get_projectile_data(_projectile_id)
	if proj_data == null:
		return
	var speed: float = proj_data.speed_cells_per_sec
	for i: int in range(_projectile_count):
		var angle: float = TAU * float(i) / float(_projectile_count)
		var vel: Vector2 = Vector2(cos(angle) * speed, sin(angle) * speed)
		sim_context.spawn_projectile(
			LaneSimulator.Faction.ALLY,
			_projectile_id,
			plant.pos_cell,
			vel,
			-1.0,
			plant.entity_id
		)
	sim_context.request_sfx("explosion")
