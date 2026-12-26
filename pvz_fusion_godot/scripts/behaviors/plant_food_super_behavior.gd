class_name PlantFoodSuperBehavior
extends EntityBehavior

## Simulation-driven 60 Hz Plant Food barrage controller attached transiently to a
## PlantEntity during Gatling or Pea-Nut volley supers. Cleans up automatically on completion.

var _projectile_id: String = "pea"
var _secondary_projectile_id: String = ""
var _secondary_chance: float = 0.0
var _shots_remaining: int = 0
var _shot_interval: float = 0.046
var _timer: float = 0.0
var _active: bool = false


func start_barrage(
	projectile_id: String,
	shot_count: int,
	duration_sec: float,
	secondary_projectile_id: String = "",
	secondary_chance: float = 0.0
) -> void:
	_projectile_id = projectile_id
	_secondary_projectile_id = secondary_projectile_id
	_secondary_chance = clampf(secondary_chance, 0.0, 1.0)
	_shots_remaining = maxi(1, shot_count)
	_shot_interval = maxf(0.016, duration_sec / float(maxi(1, _shots_remaining)))
	_timer = 0.0
	_active = true


func is_barrage_active() -> bool:
	return _active and _shots_remaining > 0


func cancel_barrage() -> void:
	_active = false
	_shots_remaining = 0
	_timer = 0.0


func get_shots_remaining() -> int:
	return _shots_remaining


func on_sim_tick(delta: float) -> void:
	if not _active:
		return
	var plant: PlantEntity = entity as PlantEntity
	if plant == null or plant.is_dead or sim_context == null:
		_active = false
		_shots_remaining = 0
		return

	_timer -= delta
	var safety: int = 0
	while _active and _timer <= 0.0 and _shots_remaining > 0 and safety < 4:
		safety += 1
		_fire_super_shot(plant)
		_shots_remaining -= 1
		_timer += _shot_interval
		if _shots_remaining <= 0:
			_active = false


func _fire_super_shot(plant: PlantEntity) -> void:
	var proj_id: String = _projectile_id
	if not _secondary_projectile_id.is_empty() and _secondary_chance > 0.0 and sim_context.randf_unit() < _secondary_chance:
		proj_id = _secondary_projectile_id
	var proj_data: ProjectileData = sim_context.get_projectile_data(proj_id)
	if proj_data == null:
		return
	var muzzle_cell: Vector2 = Vector2(plant.pos_cell.x + 0.38, plant.pos_cell.y)
	var vel_cell: Vector2 = Vector2(proj_data.speed_cells_per_sec, 0.0)
	sim_context.spawn_projectile(
		LaneSimulator.Faction.ALLY,
		proj_id,
		muzzle_cell,
		vel_cell,
		-1.0,
		plant.entity_id
	)
	plant.play_muzzle_flash()
	if (_shots_remaining % 3) == 0:
		plant.play_shoot(0.25)
		sim_context.request_sfx("gatling_pea")
