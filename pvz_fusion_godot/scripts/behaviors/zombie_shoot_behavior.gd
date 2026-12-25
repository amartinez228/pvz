class_name ZombieShootBehavior
extends EntityBehavior

## Leftward projectile firing for hybrid ranged zombies (Peashooter Zombie firing
## zombie_pea every 1.5s for 20 dmg while advancing down its lane).

var _projectile_id: String = "zombie_pea"
var _attack_rate: float = 1.5
var _damage: float = 20.0
var _range_cells: float = 9.0
var _timer: float = 0.75


func on_spawn() -> void:
	_projectile_id = _param_string("projectile_id", "zombie_pea")
	_attack_rate = maxf(0.2, _param_float("attack_rate", 1.5))
	_damage = maxf(1.0, _param_float("damage", 20.0))
	_range_cells = maxf(0.5, _param_float("range_cells", 9.0))
	_timer = _attack_rate * 0.5


func on_sim_tick(delta: float) -> void:
	var zombie: ZombieEntity = entity as ZombieEntity
	if zombie == null or zombie.is_dead or zombie.is_vaulting or sim_context == null:
		return
	if zombie.pos_cell.x > 9.3:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	if not sim_context.has_target_in_range(zombie.pos_cell, LaneSimulator.Faction.HOSTILE, _range_cells, -1.0):
		_timer = 0.2
		return
	var proj_data: ProjectileData = sim_context.get_projectile_data(_projectile_id)
	if proj_data == null:
		_timer = _attack_rate
		return
	var muzzle: Vector2 = Vector2(zombie.pos_cell.x - 0.3, zombie.pos_cell.y)
	var vel: Vector2 = Vector2(-proj_data.speed_cells_per_sec, 0.0)
	sim_context.spawn_projectile(
		LaneSimulator.Faction.HOSTILE,
		_projectile_id,
		muzzle,
		vel,
		_damage,
		zombie.entity_id
	)
	zombie.play_shoot()
	sim_context.request_sfx("shoot")
	_timer = _attack_rate
