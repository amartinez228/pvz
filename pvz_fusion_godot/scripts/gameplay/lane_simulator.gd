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
	var speed: float
	var radius: float
	var contact_dps: float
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
	clear()
	return true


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
	if not _valid_faction(faction) or not position.is_finite() or not velocity.is_finite():
		return -1
	if not _nonnegative(damage) or not _nonnegative(splash_radius) or not _nonnegative(splash_ratio):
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
	_projectiles.append(shot)
	_shot_index[shot.id] = shot
	return shot.id


## Returns an isolated snapshot. An absent/dead entity returns an empty dictionary.
func get_unit(entity_id: int) -> Dictionary:
	var unit: CombatUnit = _unit_index.get(entity_id)
	if unit == null:
		return {}
	return {"id": unit.id, "faction": unit.faction, "position": unit.position,
		"hp": unit.hp, "armor": unit.armor}


func get_projectile(entity_id: int) -> Dictionary:
	var shot: CombatProjectile = _shot_index.get(entity_id)
	if shot == null:
		return {}
	return {"id": shot.id, "position": shot.position, "remaining_hits": shot.remaining_hits}


func has_projectile(entity_id: int) -> bool:
	return _shot_index.has(entity_id)


func has_target(cell: Vector2i, faction: int) -> bool:
	if cell.y < 0 or cell.y >= _lanes.size():
		return false
	for unit: CombatUnit in _lanes[cell.y]:
		if unit.faction != faction and unit.position.x >= cell.x:
			return true
	return false


func remove_unit(entity_id: int) -> bool:
	var unit: CombatUnit = _unit_index.get(entity_id)
	if unit == null:
		return false
	_units.erase(unit)
	_forget_unit(unit)
	return true


func _forget_unit(unit: CombatUnit) -> void:
	_unit_index.erase(unit.id)
	_lanes[int(unit.position.y)].erase(unit)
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
		_move_unit(unit)
	for shot: CombatProjectile in _projectiles:
		_trace_projectile(shot)
	if _interactions.size() > 1:
		_interactions.sort_custom(_interaction_before)
	for action: Interaction in _interactions:
		_resolve(action)
	_interactions.clear()
	for shot: CombatProjectile in _projectiles:
		shot.position += shot.velocity * FIXED_STEP
		var end: Vector2 = shot.position
		if end.x < -2.0 or end.x > column_count + 3.0 or end.y < -1.0 or end.y > lane_count:
			shot.dead = true
	for index: int in range(_units.size() - 1, -1, -1):
		if _units[index].dead:
			_forget_unit(_units[index])
			_units.remove_at(index)
	for index: int in range(_projectiles.size() - 1, -1, -1):
		if _projectiles[index].dead:
			_shot_index.erase(_projectiles[index].id)
			_projectiles.remove_at(index)


func _move_unit(unit: CombatUnit) -> void:
	if unit.speed == 0.0 and unit.contact_dps == 0.0 \
			and unit.position.x >= -1.0 and unit.position.x <= column_count + 2.0:
		return
	var distance: float = absf(unit.speed * FIXED_STEP)
	var direction: float = signf(unit.speed)
	var blocker: CombatUnit = null
	for other: CombatUnit in _lanes[int(unit.position.y)]:
		if other.dead or other.faction == unit.faction:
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
	if blocker != null and unit.contact_dps > 0.0:
		_interactions.append(Interaction.new(unit.stop_time, blocker, null, unit))
	var edge: float = clampf(unit.position.x, -1.0, column_count + 2.0)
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
			_damage(target, attacker.contact_dps * FIXED_STEP, attacker.id, action.time)
		return
	if shot.dead:
		return
	var impact: Vector2 = shot.position + shot.velocity * (FIXED_STEP * action.time)
	_events.append({"type": "projectile_hit", "entity_id": shot.id,
		"target_id": target.id, "position": impact})
	_damage(target, shot.damage, shot.id, action.time)
	_splash(shot, target.id, impact, action.time)
	if shot.remaining_hits > 0:
		shot.remaining_hits -= 1
		shot.dead = shot.remaining_hits == 0
	if not shot.dead:
		shot.hit_ids[target.id] = true


func _splash(shot: CombatProjectile, primary_id: int, impact: Vector2, time: float) -> void:
	if shot.splash_radius <= 0.0 or shot.splash_ratio <= 0.0:
		return
	for unit: CombatUnit in _units:
		if unit.dead or unit.faction == shot.faction or unit.id == primary_id:
			continue
		if unit.position_at(time).distance_to(impact) <= shot.splash_radius:
			_damage(unit, shot.damage * shot.splash_ratio, shot.id, time)


func _damage(unit: CombatUnit, amount: float, source_id: int, time: float) -> void:
	var position: Vector2 = unit.position_at(time)
	var absorbed: float = minf(unit.armor, amount)
	unit.armor -= absorbed
	unit.hp = maxf(0.0, unit.hp - (amount - absorbed))
	_events.append({"type": "unit_damaged", "entity_id": unit.id,
		"source_id": source_id, "position": position, "hp": unit.hp, "armor": unit.armor})
	if unit.hp <= 0.0:
		unit.dead = true
		_events.append({"type": "unit_died", "entity_id": unit.id,
			"source_id": source_id, "position": position})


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


static func _valid_faction(faction: int) -> bool:
	return faction == Faction.ALLY or faction == Faction.HOSTILE


static func _nonnegative(value: float) -> bool:
	return is_finite(value) and value >= 0.0


func _allocate_id() -> int:
	var result: int = _next_id
	_next_id += 1
	return result
