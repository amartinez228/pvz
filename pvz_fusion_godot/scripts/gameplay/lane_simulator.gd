class_name LaneSimulator
extends RefCounted

## Presentation-independent combat in cell coordinates. Call advance() from
## _physics_process. Returned events describe the completed simulation update.
## Unit centers use integer lane coordinates. IDs remain unique across resets.

enum Faction { ALLY, HOSTILE }

const FIXED_STEP: float = 1.0 / 60.0


class CombatUnit:
	extends RefCounted
	var id: int
	var faction: int
	var position: Vector2
	var previous_position: Vector2
	var stop_time: float = 1.0
	var hp: float
	var armor: float
	var second_armor: float = 0.0
	var speed: float
	var radius: float
	var contact_dps: float
	var can_be_blocked: bool = true
	var blocks_opponents: bool = true
	var blocker_id: int = -1
	var dead: bool = false

	func position_at(time: float) -> Vector2:
		if time >= stop_time:
			return position
		return previous_position.lerp(position, time / stop_time)


class CombatProjectile:
	extends RefCounted
	var id: int
	var faction: int
	var position: Vector2
	var velocity: Vector2
	var damage: float
	var remaining_hits: int
	var splash_radius: float
	var splash_ratio: float
	var explode_on_hit: bool = false
	var explosion_radius: float = 0.0
	var explosion_damage: float = 0.0
	var explosion_lane_span: int = 1
	var damage_type: String = "normal"
	var source_unit_id: int = -1
	var projectile_id: String = ""
	var hit_ids: Dictionary = {}
	var dead: bool = false


class Interaction:
	var time: float
	var target: CombatUnit
	var shot: CombatProjectile
	var attacker: CombatUnit

	func _init(at: float, unit: CombatUnit, projectile: CombatProjectile = null,
			source: CombatUnit = null) -> void:
		time = at
		target = unit
		shot = projectile
		attacker = source


var _interactions: Array[Interaction] = []
var _unit_index: Dictionary = {}
var _shot_index: Dictionary = {}
var lane_count: int = 5
var column_count: int = 9
var min_x_bound: float = -1.0
var max_x_bound: float = 11.0
var damage_interceptor: Callable = Callable()
var _units: Array[CombatUnit] = []
var _projectiles: Array[CombatProjectile] = []
var _lanes: Array[Array] = []
var _next_id: int = 1
var _accumulator: float = 0.0
var _events: Array[Dictionary] = []


func configure(rows: int, columns: int) -> bool:
	if rows <= 0 or columns <= 0:
		return false
	lane_count = rows
	column_count = columns
	min_x_bound = -1.0
	max_x_bound = float(columns) + 2.0
	clear()
	return true


func set_x_bounds(min_x: float, max_x: float) -> void:
	if is_finite(min_x) and is_finite(max_x) and min_x < max_x:
		min_x_bound = min_x
		max_x_bound = max_x


func clear() -> void:
	_units.clear()
	_projectiles.clear()
	_lanes.clear()
	_unit_index.clear()
	_shot_index.clear()
	_events = []
	_accumulator = 0.0


## Signed speed is horizontal cells/second. Contact damage applies on collision.
## Returns -1 without mutation for invalid arguments.
func add_unit(faction: int, position: Vector2, hp: float, armor: float = 0.0,
		speed: float = 0.0, radius: float = 0.25, contact_dps: float = 0.0) -> int:
	if not _valid_faction(faction) or not position.is_finite():
		return -1
	if position.y != floorf(position.y) or position.y < 0.0 or position.y >= lane_count:
		return -1
	if not is_finite(hp) or hp <= 0.0 or not _nonnegative(armor):
		return -1
	if not is_finite(speed) or not _nonnegative(radius) or radius > 0.49 or not _nonnegative(contact_dps):
		return -1
	var unit: CombatUnit = CombatUnit.new()
	unit.id = _allocate_id()
	unit.faction = faction
	unit.position = position
	unit.previous_position = position
	unit.hp = hp
	unit.armor = armor
	unit.speed = speed
	unit.radius = radius
	unit.contact_dps = contact_dps
	_units.append(unit)
	_unit_index[unit.id] = unit
	if _lanes.is_empty():
		for lane: int in range(lane_count):
			_lanes.append([])
	_lanes[int(position.y)].append(unit)
	return unit.id


## Velocity supports either direction and diagonal travel. -1 hits means piercing.
func add_projectile(faction: int, position: Vector2, velocity: Vector2, damage: float,
		max_hits: int = 1, splash_radius: float = 0.0, splash_ratio: float = 0.0) -> int:
	return add_projectile_ex(
		faction, position, velocity, damage, max_hits, splash_radius, splash_ratio,
		false, 0.0, 0.0, 1, "normal", -1, ""
	)


## Extended projectile registration supporting single-hit explode_on_hit, damage_type,
## firing plant attribution (for Sun-Pea hit counters), and projectile ID metadata.
func add_projectile_ex(
	faction: int,
	position: Vector2,
	velocity: Vector2,
	damage: float,
	max_hits: int = 1,
	splash_radius: float = 0.0,
	splash_ratio: float = 0.0,
	explode_on_hit: bool = false,
	explosion_radius: float = 0.0,
	explosion_damage: float = 0.0,
	explosion_lane_span: int = 1,
	damage_type: String = "normal",
	source_unit_id: int = -1,
	projectile_id: String = ""
) -> int:
	if not _valid_faction(faction) or not position.is_finite() or not velocity.is_finite():
		return -1
	if not _nonnegative(damage) or not _nonnegative(splash_radius) or not _nonnegative(splash_ratio):
		return -1
	if not _nonnegative(explosion_radius) or not _nonnegative(explosion_damage) or explosion_lane_span < 0:
		return -1
	if max_hits != -1 and max_hits < 1:
		return -1
	var shot: CombatProjectile = CombatProjectile.new()
	shot.id = _allocate_id()
	shot.faction = faction
	shot.position = position
	shot.velocity = velocity
	shot.damage = damage
	shot.remaining_hits = max_hits
	shot.splash_radius = splash_radius
	shot.splash_ratio = splash_ratio
	shot.explode_on_hit = explode_on_hit
	shot.explosion_radius = explosion_radius
	shot.explosion_damage = explosion_damage
	shot.explosion_lane_span = explosion_lane_span
	shot.damage_type = damage_type
	shot.source_unit_id = source_unit_id
	shot.projectile_id = projectile_id
	_projectiles.append(shot)
	_shot_index[shot.id] = shot
	return shot.id


## Returns an isolated snapshot. An absent/dead entity returns an empty dictionary.
func get_unit(entity_id: int) -> Dictionary:
	var unit: CombatUnit = _unit_index.get(entity_id)
	if unit == null or unit.dead:
		return {}
	return {"id": unit.id, "faction": unit.faction, "position": unit.position,
		"hp": unit.hp, "armor": unit.armor}


func is_unit_alive(entity_id: int) -> bool:
	var unit: CombatUnit = _unit_index.get(entity_id)
	return unit != null and not unit.dead


func set_unit_second_armor(entity_id: int, amount: float) -> bool:
	var unit: CombatUnit = _unit_index.get(entity_id)
	if unit == null or unit.dead or not _nonnegative(amount):
		return false
	unit.second_armor = amount
	return true


func set_unit_armor(entity_id: int, amount: float) -> bool:
	var unit: CombatUnit = _unit_index.get(entity_id)
	if unit == null or unit.dead or not _nonnegative(amount):
		return false
	unit.armor = amount
	return true


func get_unit_second_armor(entity_id: int) -> float:
	var unit: CombatUnit = _unit_index.get(entity_id)
	if unit == null or unit.dead:
		return 0.0
	return unit.second_armor


func set_unit_speed(entity_id: int, speed: float) -> bool:
	var unit: CombatUnit = _unit_index.get(entity_id)
	if unit == null or unit.dead or not is_finite(speed):
		return false
	unit.speed = speed
	return true


func set_unit_position(entity_id: int, new_pos: Vector2) -> bool:
	var unit: CombatUnit = _unit_index.get(entity_id)
	if unit == null or unit.dead or not new_pos.is_finite():
		return false
	if new_pos.y != floorf(new_pos.y) or new_pos.y < 0.0 or new_pos.y >= lane_count:
		return false
	var old_lane: int = int(unit.position.y)
	var new_lane: int = int(new_pos.y)
	if old_lane != new_lane and old_lane >= 0 and old_lane < _lanes.size():
		_lanes[old_lane].erase(unit)
		_lanes[new_lane].append(unit)
	unit.position = new_pos
	unit.previous_position = new_pos
	return true


func set_unit_blocking(entity_id: int, can_be_blocked: bool, blocks_opponents: bool) -> bool:
	var unit: CombatUnit = _unit_index.get(entity_id)
	if unit == null or unit.dead:
		return false
	unit.can_be_blocked = can_be_blocked
	unit.blocks_opponents = blocks_opponents
	if not can_be_blocked:
		unit.blocker_id = -1
	return true


func get_unit_blocker_id(entity_id: int) -> int:
	var unit: CombatUnit = _unit_index.get(entity_id)
	if unit == null or unit.dead:
		return -1
	if unit.blocker_id == -1:
		return -1
	var blocker: CombatUnit = _unit_index.get(unit.blocker_id)
	if blocker == null or blocker.dead:
		unit.blocker_id = -1
		return -1
	return unit.blocker_id


func heal_unit(entity_id: int, amount: float, max_hp: float) -> float:
	var unit: CombatUnit = _unit_index.get(entity_id)
	if unit == null or unit.dead or not _nonnegative(amount) or not is_finite(max_hp) or max_hp <= 0.0:
		return 0.0
	var before: float = unit.hp
	unit.hp = minf(max_hp, unit.hp + amount)
	return maxf(0.0, unit.hp - before)


func get_projectile(entity_id: int) -> Dictionary:
	var shot: CombatProjectile = _shot_index.get(entity_id)
	if shot == null or shot.dead:
		return {}
	return {"id": shot.id, "position": shot.position, "remaining_hits": shot.remaining_hits}


func has_projectile(entity_id: int) -> bool:
	var shot: CombatProjectile = _shot_index.get(entity_id)
	return shot != null and not shot.dead


func has_target(cell: Vector2i, faction: int) -> bool:
	if cell.y < 0 or cell.y >= _lanes.size():
		return false
	for unit: CombatUnit in _lanes[cell.y]:
		if not unit.dead and unit.faction != faction and unit.position.x >= cell.x:
			return true
	return false


## Direction- and range-aware target detection for plants (direction=+1) and shooter zombies (direction=-1).
func has_target_in_range(origin: Vector2, faction: int, range_cells: float, direction: float = 1.0) -> bool:
	var lane: int = int(floorf(origin.y))
	if lane < 0 or lane >= _lanes.size():
		return false
	var dir: float = 1.0 if direction >= 0.0 else -1.0
	for unit: CombatUnit in _lanes[lane]:
		if unit.dead or unit.faction == faction:
			continue
		var dx: float = (unit.position.x - origin.x) * dir
		if dx >= -0.35 and dx <= range_cells:
			return true
	return false


## Returns horizontal distance in cells to the nearest opposing unit in the given direction, or INF.
func get_nearest_target_distance(origin: Vector2, faction: int, direction: float = 1.0) -> float:
	var lane: int = int(floorf(origin.y))
	if lane < 0 or lane >= _lanes.size():
		return INF
	var dir: float = 1.0 if direction >= 0.0 else -1.0
	var best: float = INF
	for unit: CombatUnit in _lanes[lane]:
		if unit.dead or unit.faction == faction:
			continue
		var dx: float = (unit.position.x - origin.x) * dir
		if dx >= -0.35 and dx < best:
			best = maxf(0.0, dx)
	return best


## Returns the entity_id of the nearest opposing unit within max_range in the given direction, or -1.
func get_nearest_target_id(origin: Vector2, faction: int, max_range: float, direction: float = 1.0) -> int:
	var lane: int = int(floorf(origin.y))
	if lane < 0 or lane >= _lanes.size():
		return -1
	var dir: float = 1.0 if direction >= 0.0 else -1.0
	var best_dist: float = INF
	var best_id: int = -1
	for unit: CombatUnit in _lanes[lane]:
		if unit.dead or unit.faction == faction:
			continue
		var dx: float = (unit.position.x - origin.x) * dir
		if dx >= -0.35 and dx <= max_range:
			var dist: float = maxf(0.0, dx)
			if dist < best_dist or (dist == best_dist and (best_id == -1 or unit.id < best_id)):
				best_dist = dist
				best_id = unit.id
	return best_id


## Returns snapshots of all live units in a specific lane (filtered by faction when faction >= 0).
func get_units_in_lane(lane: int, faction: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if lane < 0 or lane >= _lanes.size():
		return out
	for unit: CombatUnit in _lanes[lane]:
		if unit.dead:
			continue
		if faction >= 0 and unit.faction != faction:
			continue
		out.append({
			"id": unit.id,
			"faction": unit.faction,
			"position": unit.position,
			"hp": unit.hp,
			"armor": unit.armor,
			"second_armor": unit.second_armor,
			"radius": unit.radius,
		})
	return out


## Direct damage entry point for behaviors (bites, lawnmowers, thorns, etc.).
## Marks unit dead synchronously on lethal hit; call flush_dead_entities() at tick end.
func apply_damage(
	entity_id: int,
	amount: float,
	damage_type: String = "normal",
	source_id: int = -1,
	bypass_second_armor: bool = false,
	is_ash: bool = false
) -> Dictionary:
	var unit: CombatUnit = _unit_index.get(entity_id)
	if unit == null or unit.dead or not _nonnegative(amount):
		return {"hit": false, "killed": false, "cancelled": false, "hp": 0.0, "armor": 0.0, "second_armor": 0.0, "amount_dealt": 0.0}
	return _apply_damage_to_unit(unit, amount, source_id, 1.0, damage_type, bypass_second_armor, is_ash, false)


## Executes a circular Euclidean or 3x3 Chebyshev box AoE explosion against target_faction.
## Returns {"hit_ids": Array[int], "killed_ids": Array[int], "healed_ally_ids": Array[int]}.
func trigger_aoe_explosion(
	center: Vector2,
	target_faction: int,
	damage: float,
	radius_cells: float,
	lane_span: int,
	is_box_chebyshev: bool,
	damage_type: String = "explode",
	source_id: int = -1,
	is_ash: bool = false
) -> Dictionary:
	var hit_ids: Array[int] = []
	var killed_ids: Array[int] = []
	var healed_ally_ids: Array[int] = []
	if _lanes.is_empty() or not center.is_finite() or not _nonnegative(damage):
		return {"hit_ids": hit_ids, "killed_ids": killed_ids, "healed_ally_ids": healed_ally_ids}
	var center_lane: int = clampi(int(roundf(center.y)), 0, lane_count - 1)
	var first_lane: int = maxi(0, center_lane - maxi(0, lane_span))
	var last_lane: int = mini(lane_count - 1, center_lane + maxi(0, lane_span))
	var candidates: Array[CombatUnit] = []
	var cherry_allies: Array[CombatUnit] = []
	for lane: int in range(first_lane, last_lane + 1):
		for unit: CombatUnit in _lanes[lane]:
			if unit.dead:
				continue
			var in_area: bool = false
			if is_box_chebyshev:
				in_area = absf(unit.position.x - center.x) <= radius_cells and abs(lane - center_lane) <= lane_span
			else:
				in_area = unit.position.distance_to(center) <= radius_cells + unit.radius * 0.5
			if not in_area:
				continue
			if unit.faction == target_faction:
				candidates.append(unit)
			elif damage_type == "cherry_explode" and unit.faction == Faction.ALLY and unit.id != source_id:
				cherry_allies.append(unit)
	candidates.sort_custom(_unit_id_before)
	for target: CombatUnit in candidates:
		if target.dead:
			continue
		var res: Dictionary = _apply_damage_to_unit(target, damage, source_id, 1.0, damage_type, true, is_ash, false)
		if res.get("hit", false) == true:
			hit_ids.append(target.id)
		if res.get("killed", false) == true:
			killed_ids.append(target.id)
	# Notify friendly plants with cherry_heal (e.g. Cherry-Nut heals +200 HP from cherry blasts).
	if damage_interceptor.is_valid() and not cherry_allies.is_empty():
		cherry_allies.sort_custom(_unit_id_before)
		for ally: CombatUnit in cherry_allies:
			if ally.dead:
				continue
			var ctx: DamageContext = DamageContext.new(ally.id, source_id, damage, "cherry_explode", true, false)
			ctx.cancel = true
			damage_interceptor.call(ctx)
			healed_ally_ids.append(ally.id)
	return {"hit_ids": hit_ids, "killed_ids": killed_ids, "healed_ally_ids": healed_ally_ids}


## Removes any units or projectiles marked dead outside _tick() safely at tick end.
func flush_dead_entities() -> void:
	for index: int in range(_units.size() - 1, -1, -1):
		if _units[index].dead:
			_forget_unit(_units[index])
			_units.remove_at(index)
	for index: int in range(_projectiles.size() - 1, -1, -1):
		if _projectiles[index].dead:
			_shot_index.erase(_projectiles[index].id)
			_projectiles.remove_at(index)


func remove_unit(entity_id: int) -> bool:
	var unit: CombatUnit = _unit_index.get(entity_id)
	if unit == null:
		return false
	unit.dead = true
	_units.erase(unit)
	_forget_unit(unit)
	return true


func _forget_unit(unit: CombatUnit) -> void:
	_unit_index.erase(unit.id)
	var lane: int = int(unit.position.y)
	if lane >= 0 and lane < _lanes.size():
		_lanes[lane].erase(unit)
	for shot: CombatProjectile in _projectiles:
		if not shot.hit_ids.is_empty():
			shot.hit_ids.erase(unit.id)


func advance(delta: float) -> Array[Dictionary]:
	_events = []
	# Reject deltas too large for subtracting one step to make progress.
	if not _nonnegative(delta) or delta - FIXED_STEP == delta:
		return _events
	_accumulator += delta
	while _accumulator + 1e-9 >= FIXED_STEP:
		if _units.is_empty() and _projectiles.is_empty():
			_accumulator = fmod(_accumulator, FIXED_STEP)
			if _accumulator + 1e-9 >= FIXED_STEP:
				_accumulator = 0.0
			break
		_tick()
		_accumulator = maxf(0.0, _accumulator - FIXED_STEP)
	return _events


func _tick() -> void:
	for unit: CombatUnit in _units:
		unit.previous_position = unit.position
	for unit: CombatUnit in _units:
		if not unit.dead:
			_move_unit(unit)
	for shot: CombatProjectile in _projectiles:
		if not shot.dead:
			_trace_projectile(shot)
	if _interactions.size() > 1:
		_interactions.sort_custom(_interaction_before)
	for action: Interaction in _interactions:
		_resolve(action)
	_interactions.clear()
	for shot: CombatProjectile in _projectiles:
		if shot.dead:
			continue
		shot.position += shot.velocity * FIXED_STEP
		var end: Vector2 = shot.position
		if end.x < min_x_bound - 1.0 or end.x > max_x_bound + 1.0 or end.y < -1.0 or end.y > lane_count:
			shot.dead = true
	flush_dead_entities()


func _move_unit(unit: CombatUnit) -> void:
	if unit.speed == 0.0 and unit.contact_dps == 0.0 \
			and unit.position.x >= min_x_bound and unit.position.x <= max_x_bound:
		unit.blocker_id = -1
		return
	var distance: float = absf(unit.speed * FIXED_STEP)
	var direction: float = signf(unit.speed)
	var blocker: CombatUnit = null
	if unit.can_be_blocked:
		for other: CombatUnit in _lanes[int(unit.position.y)]:
			if other.dead or other.faction == unit.faction or not other.blocks_opponents:
				continue
			var offset: float = (other.position.x - unit.position.x) * direction
			if direction == 0.0:
				offset = absf(other.position.x - unit.position.x)
			var gap: float = maxf(0.0, offset - unit.radius - other.radius)
			if offset >= 0.0 and gap <= distance and (blocker == null or gap < distance):
				distance = gap
				blocker = other
	unit.position.x += direction * distance
	unit.stop_time = distance / absf(unit.speed * FIXED_STEP) if unit.speed != 0.0 else 0.0
	unit.blocker_id = blocker.id if blocker != null else -1
	if blocker != null and unit.contact_dps > 0.0:
		_interactions.append(Interaction.new(unit.stop_time, blocker, null, unit))
	var edge: float = clampf(unit.position.x, min_x_bound, max_x_bound)
	if edge != unit.position.x:
		var at: float = 0.0
		if unit.speed != 0.0:
			at = (edge - unit.previous_position.x) / (unit.speed * FIXED_STEP)
		_interactions.append(Interaction.new(clampf(at, 0.0, 1.0), unit))


func _trace_projectile(shot: CombatProjectile) -> void:
	var start: Vector2 = shot.position
	var finish: Vector2 = start + shot.velocity * FIXED_STEP
	var first_lane: int = maxi(0, int(ceilf(minf(start.y, finish.y) - 0.49)))
	var last_lane: int = mini(lane_count - 1, int(floorf(maxf(start.y, finish.y) + 0.49)))
	for lane: int in range(first_lane, last_lane + 1):
		for unit: CombatUnit in _lanes[lane]:
			if unit.dead or unit.faction == shot.faction or shot.hit_ids.has(unit.id):
				continue
			var time: float = _impact_time(start, finish, unit)
			if time >= 0.0:
				_interactions.append(Interaction.new(time, unit, shot))


# Resolve across all shots before committing later impacts, contact or exits.
func _resolve(action: Interaction) -> void:
	var target: CombatUnit = action.target
	if target.dead:
		return
	var shot: CombatProjectile = action.shot
	if shot == null:
		var attacker: CombatUnit = action.attacker
		if attacker == null:
			target.dead = true
			_events.append({"type": "unit_exited", "entity_id": target.id,
				"faction": target.faction, "position": target.position})
		elif not attacker.dead:
			_apply_damage_to_unit(target, attacker.contact_dps * FIXED_STEP, attacker.id, action.time, "contact", false, false, true)
		return
	if shot.dead:
		return
	var impact: Vector2 = shot.position + shot.velocity * (FIXED_STEP * action.time)
	_events.append({
		"type": "projectile_hit",
		"entity_id": shot.id,
		"target_id": target.id,
		"position": impact,
		"projectile_id": shot.projectile_id,
		"source_unit_id": shot.source_unit_id,
		"faction": shot.faction,
	})
	if shot.explode_on_hit:
		_resolve_projectile_explosion(shot, impact, action.time)
	else:
		_apply_damage_to_unit(target, shot.damage, shot.id, action.time, shot.damage_type, false, false, true)
		_splash(shot, target.id, impact, action.time)
	if shot.remaining_hits > 0:
		shot.remaining_hits -= 1
		shot.dead = shot.remaining_hits == 0
	if not shot.dead:
		shot.hit_ids[target.id] = true


func _resolve_projectile_explosion(shot: CombatProjectile, impact: Vector2, time: float) -> void:
	var impact_lane: int = clampi(int(roundf(impact.y)), 0, lane_count - 1)
	var first_lane: int = maxi(0, impact_lane - shot.explosion_lane_span)
	var last_lane: int = mini(lane_count - 1, impact_lane + shot.explosion_lane_span)
	var hit_ids: Array[int] = []
	var killed_ids: Array[int] = []
	var targets: Array[CombatUnit] = []
	var cherry_allies: Array[CombatUnit] = []
	for lane: int in range(first_lane, last_lane + 1):
		for unit: CombatUnit in _lanes[lane]:
			if unit.dead:
				continue
			if unit.position_at(time).distance_to(impact) <= shot.explosion_radius + unit.radius * 0.5:
				if unit.faction != shot.faction:
					targets.append(unit)
				elif shot.damage_type == "cherry_explode" and unit.faction == Faction.ALLY:
					cherry_allies.append(unit)
	targets.sort_custom(_unit_id_before)
	for unit: CombatUnit in targets:
		if unit.dead:
			continue
		var res: Dictionary = _apply_damage_to_unit(
			unit, shot.explosion_damage, shot.id, time, shot.damage_type, true, false, true
		)
		if res.get("hit", false) == true:
			hit_ids.append(unit.id)
		if res.get("killed", false) == true:
			killed_ids.append(unit.id)
	if damage_interceptor.is_valid() and not cherry_allies.is_empty():
		cherry_allies.sort_custom(_unit_id_before)
		for ally: CombatUnit in cherry_allies:
			if ally.dead:
				continue
			var ctx: DamageContext = DamageContext.new(ally.id, shot.id, shot.explosion_damage, "cherry_explode", true, false)
			ctx.cancel = true
			damage_interceptor.call(ctx)
	_events.append({
		"type": "projectile_exploded",
		"entity_id": shot.id,
		"projectile_id": shot.projectile_id,
		"position": impact,
		"radius": shot.explosion_radius,
		"damage_type": shot.damage_type,
		"hit_ids": hit_ids,
		"killed_ids": killed_ids,
	})


func _splash(shot: CombatProjectile, primary_id: int, impact: Vector2, time: float) -> void:
	if shot.splash_radius <= 0.0 or shot.splash_ratio <= 0.0:
		return
	var splash_type: String = shot.damage_type if shot.damage_type.contains("explode") else "splash"
	for unit: CombatUnit in _units:
		if unit.dead or unit.faction == shot.faction or unit.id == primary_id:
			continue
		if unit.position_at(time).distance_to(impact) <= shot.splash_radius:
			_apply_damage_to_unit(
				unit, shot.damage * shot.splash_ratio, shot.id, time, splash_type, false, false, true
			)


func _apply_damage_to_unit(
	unit: CombatUnit,
	amount: float,
	source_id: int,
	time: float,
	damage_type: String,
	bypass_second_armor: bool,
	is_ash: bool,
	record_events: bool
) -> Dictionary:
	var effective_amount: float = amount
	var effective_bypass: bool = bypass_second_armor
	var effective_ash: bool = is_ash
	if damage_interceptor.is_valid():
		var ctx: DamageContext = DamageContext.new(unit.id, source_id, amount, damage_type, bypass_second_armor, is_ash)
		damage_interceptor.call(ctx)
		if ctx.cancel:
			return {
				"hit": false,
				"killed": false,
				"cancelled": true,
				"hp": unit.hp,
				"armor": unit.armor,
				"second_armor": unit.second_armor,
				"amount_dealt": 0.0,
			}
		effective_amount = maxf(0.0, ctx.amount)
		effective_bypass = ctx.bypass_second_armor
		effective_ash = ctx.is_ash
	var position: Vector2 = unit.position_at(time)
	var remaining: float = effective_amount
	if not effective_bypass and unit.second_armor > 0.0:
		var absorbed_second: float = minf(unit.second_armor, remaining)
		unit.second_armor -= absorbed_second
		remaining -= absorbed_second
	if unit.armor > 0.0 and remaining > 0.0:
		var absorbed_first: float = minf(unit.armor, remaining)
		unit.armor -= absorbed_first
		remaining -= absorbed_first
	if remaining > 0.0:
		unit.hp = maxf(0.0, unit.hp - remaining)
	var killed: bool = unit.hp <= 0.0
	if record_events:
		_events.append({
			"type": "unit_damaged",
			"entity_id": unit.id,
			"source_id": source_id,
			"position": position,
			"hp": unit.hp,
			"armor": unit.armor,
			"second_armor": unit.second_armor,
			"amount": effective_amount,
			"damage_type": damage_type,
			"is_ash": effective_ash,
		})
	if killed:
		unit.dead = true
		if record_events:
			_events.append({
				"type": "unit_died",
				"entity_id": unit.id,
				"source_id": source_id,
				"position": position,
				"damage_type": damage_type,
				"is_ash": effective_ash,
			})
	return {
		"hit": true,
		"killed": killed,
		"cancelled": false,
		"hp": unit.hp,
		"armor": unit.armor,
		"second_armor": unit.second_armor,
		"amount_dealt": effective_amount,
	}


static func _impact_time(start: Vector2, finish: Vector2, unit: CombatUnit) -> float:
	# A blocked unit travels at full speed until contact, then stays still.
	if unit.stop_time == 1.0 or unit.previous_position == unit.position:
		return _intersection_time(start - unit.previous_position, finish - unit.position, unit.radius)
	var split: Vector2 = start.lerp(finish, unit.stop_time) - unit.position
	var moving: float = _intersection_time(start - unit.previous_position, split, unit.radius)
	if moving >= 0.0:
		return moving * unit.stop_time
	var stopped: float = _intersection_time(split, finish - unit.position, unit.radius)
	return unit.stop_time + stopped * (1.0 - unit.stop_time) if stopped >= 0.0 else -1.0


static func _intersection_time(start: Vector2, finish: Vector2, radius: float) -> float:
	var c: float = start.x * start.x + start.y * start.y - radius * radius
	if c <= 0.0:
		return 0.0
	var travel: Vector2 = finish - start
	var a: float = travel.x * travel.x + travel.y * travel.y
	if a <= 0.0:
		return -1.0
	var b: float = 2.0 * (start.x * travel.x + start.y * travel.y)
	var discriminant: float = b * b - 4.0 * a * c
	if discriminant < 0.0:
		return -1.0
	var time: float = (-b - sqrt(discriminant)) / (2.0 * a)
	if time >= 0.0 and time <= 1.0:
		return time
	return -1.0


static func _interaction_before(left: Interaction, right: Interaction) -> bool:
	if left.time != right.time:
		return left.time < right.time
	if left.shot != right.shot:
		return right.shot == null or (left.shot != null and left.shot.id < right.shot.id)
	if left.attacker != right.attacker:
		return right.attacker == null or (left.attacker != null and left.attacker.id < right.attacker.id)
	return left.target.id < right.target.id


static func _unit_id_before(left: CombatUnit, right: CombatUnit) -> bool:
	return left.id < right.id


static func _valid_faction(faction: int) -> bool:
	return faction == Faction.ALLY or faction == Faction.HOSTILE


static func _nonnegative(value: float) -> bool:
	return is_finite(value) and value >= 0.0


func _allocate_id() -> int:
	var result: int = _next_id
	_next_id += 1
	return result
