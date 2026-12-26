class_name ExtraBehaviors
extends RefCounted

## Additional schema-validated modular behaviors (data-driven extensibility for
## future JSON plants and zombies without touching core gameplay scripts).


class PlantRegrowBehavior:
	extends EntityBehavior
	var _heal_per_sec: float = 10.0

	func on_spawn() -> void:
		_heal_per_sec = maxf(0.0, _param_float("heal_per_sec", 10.0))

	func on_sim_tick(delta: float) -> void:
		var plant: PlantEntity = entity as PlantEntity
		if plant == null or plant.is_dead or sim_context == null or _heal_per_sec <= 0.0:
			return
		if plant.current_hp < plant.max_hp:
			sim_context.heal_plant(plant.entity_id, _heal_per_sec * delta)


class PlantSlowAuraBehavior:
	extends EntityBehavior
	var _slow_factor: float = 0.5
	var _radius_cells: float = 2.0
	var _pulse_timer: float = 0.0

	func on_spawn() -> void:
		_slow_factor = clampf(_param_float("slow_factor", 0.5), 0.1, 1.0)
		_radius_cells = maxf(0.5, _param_float("radius_cells", 2.0))
		_pulse_timer = 0.0

	func on_sim_tick(delta: float) -> void:
		var plant: PlantEntity = entity as PlantEntity
		if plant == null or plant.is_dead or sim_context == null:
			return
		_pulse_timer -= delta
		if _pulse_timer > 0.0:
			return
		_pulse_timer = 0.25
		var first_lane: int = maxi(0, plant.lane - 1)
		var last_lane: int = mini(4, plant.lane + 1)
		for lane: int in range(first_lane, last_lane + 1):
			var units: Array[Dictionary] = sim_context.get_units_in_lane(lane, LaneSimulator.Faction.HOSTILE)
			for u: Dictionary in units:
				var pos_raw: Variant = u.get("position", Vector2.INF)
				var uid_raw: Variant = u.get("id", -1)
				if pos_raw is Vector2 and uid_raw is int:
					var uid: int = uid_raw
					if (pos_raw as Vector2).distance_to(plant.pos_cell) <= _radius_cells:
						sim_context.apply_slow_to_zombie(uid, _slow_factor, 0.5)


class PlantExplodeOnBiteBehavior:
	extends EntityBehavior
	var _radius: float = 1.0
	var _damage: float = 200.0
	var _lane_span: int = 0
	var _cooldown: float = 1.5
	var _timer: float = 0.0

	func on_spawn() -> void:
		_radius = maxf(0.25, _param_float("explosion_radius_cells", 1.0))
		_damage = maxf(1.0, _param_float("explosion_damage", 200.0))
		_lane_span = maxi(0, _param_int("lane_span", 0))
		_cooldown = maxf(0.1, _param_float("cooldown", 1.5))
		_timer = 0.0

	func on_sim_tick(delta: float) -> void:
		if _timer > 0.0:
			_timer = maxf(0.0, _timer - delta)

	func on_damaged(_amount: float, damage_type: String) -> void:
		if damage_type != "bite" or _timer > 0.0 or sim_context == null:
			return
		var plant: PlantEntity = entity as PlantEntity
		if plant == null or plant.is_dead:
			return
		_timer = _cooldown
		sim_context.trigger_explosion(
			plant, plant.pos_cell, LaneSimulator.Faction.HOSTILE,
			_damage, _radius, _lane_span, false, "explode", false, false
		)


class PlantDamageReflectBehavior:
	extends EntityBehavior
	var _reflect_damage: float = 20.0
	var _cooldown: float = 0.5
	var _timer: float = 0.0

	func on_spawn() -> void:
		_reflect_damage = maxf(1.0, _param_float("reflect_damage", 20.0))
		_cooldown = maxf(0.0, _param_float("cooldown", 0.5))
		_timer = 0.0

	func on_sim_tick(delta: float) -> void:
		if _timer > 0.0:
			_timer = maxf(0.0, _timer - delta)

	func on_damaged(_amount: float, damage_type: String) -> void:
		if damage_type != "bite" or _timer > 0.0 or sim_context == null:
			return
		var plant: PlantEntity = entity as PlantEntity
		if plant == null or plant.is_dead:
			return
		_timer = _cooldown
		var units: Array[Dictionary] = sim_context.get_units_in_lane(plant.lane, LaneSimulator.Faction.HOSTILE)
		var closest_uid: int = -1
		var closest_dist: float = INF
		for u: Dictionary in units:
			var pos_raw: Variant = u.get("position", Vector2.INF)
			var uid_raw: Variant = u.get("id", -1)
			if pos_raw is Vector2 and uid_raw is int:
				var dx: float = (pos_raw as Vector2).x - plant.pos_cell.x
				if dx >= -0.25 and dx <= 0.72:
					var dist: float = absf(dx)
					if dist < closest_dist:
						closest_dist = dist
						closest_uid = uid_raw
		if closest_uid >= 0:
			sim_context.apply_direct_damage(closest_uid, _reflect_damage, "reflect", plant.entity_id, false, false)


class PlantKnockbackPulseBehavior:
	extends EntityBehavior
	var _push_cells: float = 0.35
	var _cooldown: float = 4.5
	var _range_cells: float = 1.05
	var _pulse_damage: float = 0.0
	var _timer: float = 0.0

	func on_spawn() -> void:
		_push_cells = maxf(0.1, _param_float("push_cells", 0.35))
		_cooldown = maxf(0.5, _param_float("cooldown", 4.5))
		_range_cells = maxf(0.4, _param_float("range_cells", 1.05))
		_pulse_damage = maxf(0.0, _param_float("pulse_damage", 0.0))
		_timer = _cooldown

	func on_sim_tick(delta: float) -> void:
		var plant: PlantEntity = entity as PlantEntity
		if plant == null or plant.is_dead or sim_context == null or sim_context.simulator == null:
			return
		_timer -= delta
		if _timer > 0.0:
			return
		var pushed_any: bool = false
		var units: Array[Dictionary] = sim_context.get_units_in_lane(plant.lane, LaneSimulator.Faction.HOSTILE)
		for u: Dictionary in units:
			var pos_raw: Variant = u.get("position", Vector2.INF)
			var uid_raw: Variant = u.get("id", -1)
			if pos_raw is Vector2 and uid_raw is int:
				var p: Vector2 = pos_raw
				var uid: int = uid_raw
				if p.x >= plant.pos_cell.x - 0.15 and p.x <= plant.pos_cell.x + _range_cells:
					sim_context.simulator.set_unit_position(uid, Vector2(minf(9.4, p.x + _push_cells), p.y))
					if _pulse_damage > 0.0:
						sim_context.apply_direct_damage(uid, _pulse_damage, "sun_pulse", plant.entity_id, false, false)
					pushed_any = true
		if pushed_any:
			_timer = _cooldown


class PlantSunOnHitBehavior:
	extends EntityBehavior
	var _sun_amount: int = 5
	var _hits_required: int = 3
	var _hits: int = 0

	func on_spawn() -> void:
		_sun_amount = maxi(1, _param_int("sun_amount", 5))
		_hits_required = maxi(1, _param_int("hits_required", 3))
		_hits = 0

	func on_projectile_hit_target(_target_sim_id: int, _projectile_id: String, hit_world_pos: Vector2) -> void:
		if sim_context == null:
			return
		_hits += 1
		if _hits >= _hits_required:
			_hits = 0
			sim_context.spawn_sun(_sun_amount, hit_world_pos, false)


class PlantSunOnKillBehavior:
	extends EntityBehavior
	var _sun_amount: int = 25
	var _chance: float = 1.0

	func on_spawn() -> void:
		_sun_amount = maxi(1, _param_int("sun_amount", 25))
		_chance = clampf(_param_float("chance", 1.0), 0.0, 1.0)

	func on_explosion_resolved(_hit_target_ids: Array[int], killed_target_ids: Array[int]) -> void:
		var plant: PlantEntity = entity as PlantEntity
		if plant == null or sim_context == null or killed_target_ids.is_empty():
			return
		var pos: Vector2 = sim_context.cell_to_world(plant.pos_cell)
		for _i: int in range(killed_target_ids.size()):
			if _chance >= 1.0 or randf() <= _chance:
				sim_context.spawn_sun(_sun_amount, pos, false)


class ZombieExplodeOnDeathBehavior:
	extends EntityBehavior
	var _radius: float = 1.5
	var _damage: float = 500.0

	func on_spawn() -> void:
		_radius = maxf(0.25, _param_float("explosion_radius_cells", 1.5))
		_damage = maxf(1.0, _param_float("explosion_damage", 500.0))

	func on_death(reason: String) -> void:
		if reason != "killed":
			return
		var zombie: ZombieEntity = entity as ZombieEntity
		if zombie == null or sim_context == null:
			return
		sim_context.trigger_explosion(
			zombie, zombie.pos_cell, LaneSimulator.Faction.ALLY,
			_damage, _radius, 1, false, "explode", false, false
		)


class ZombieShieldBlockBehavior:
	extends EntityBehavior
	var _blocks_linear: bool = true
	var _pierced_by_splash: bool = true

	func on_spawn() -> void:
		_blocks_linear = _param_bool("blocks_linear", true)
		_pierced_by_splash = _param_bool("pierced_by_splash", true)

	func on_before_damage(dmg_ctx: DamageContext) -> void:
		if not _blocks_linear:
			dmg_ctx.bypass_second_armor = true
		elif _pierced_by_splash and (dmg_ctx.damage_type.contains("explode") or dmg_ctx.damage_type == "splash"):
			dmg_ctx.bypass_second_armor = true


class ZombieSummonOnDeathBehavior:
	extends EntityBehavior
	var _zombie_id: String = "normal_zombie"
	var _count: int = 1

	func on_spawn() -> void:
		_zombie_id = _param_string("zombie_id", "normal_zombie")
		_count = maxi(1, _param_int("count", 1))

	func on_death(reason: String) -> void:
		if reason != "killed":
			return
		var zombie: ZombieEntity = entity as ZombieEntity
		if zombie == null or sim_context == null or _zombie_id.is_empty():
			return
		for i: int in range(_count):
			sim_context.spawn_zombie_at(_zombie_id, zombie.lane, minf(9.4, zombie.pos_cell.x + float(i) * 0.25), zombie.wave_index)


class ZombieDropSunOnDeathBehavior:
	extends EntityBehavior
	var _sun_amount: int = 25

	func on_spawn() -> void:
		_sun_amount = maxi(1, _param_int("sun_amount", 25))

	func on_death(reason: String) -> void:
		if reason != "killed":
			return
		var zombie: ZombieEntity = entity as ZombieEntity
		if zombie == null or sim_context == null:
			return
		sim_context.spawn_sun(_sun_amount, sim_context.cell_to_world(zombie.pos_cell), false)
