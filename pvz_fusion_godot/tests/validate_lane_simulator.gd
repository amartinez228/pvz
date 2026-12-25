extends SceneTree

const SIMULATOR: GDScript = preload("res://scripts/gameplay/lane_simulator.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	_test_sweeps()
	_test_piercing_and_armor()
	_test_diagonal_and_relative_motion()
	_test_splash()
	_test_timeline()
	_test_movement_and_reset()
	_test_fixed_steps()
	if _failures.is_empty():
		print("ALL LANE SIMULATOR CHECKS PASSED")
		quit(0)
	else:
		for failure: String in _failures:
			push_error(failure)
		quit(1)


func _test_sweeps() -> void:
	var sim: LaneSimulator = SIMULATOR.new()
	var far: int = sim.add_unit(1, Vector2(6.0, 0.0), 100.0)
	var near: int = sim.add_unit(1, Vector2(2.0, 0.0), 100.0)
	var other_lane: int = sim.add_unit(1, Vector2(1.0, 1.0), 100.0)
	var ally: int = sim.add_unit(0, Vector2(1.0, 0.0), 100.0)
	var shot: int = sim.add_projectile(0, Vector2.ZERO, Vector2(600.0, 0.0), 20.0)
	var events: Array[Dictionary] = sim.advance(LaneSimulator.FIXED_STEP)
	_expect(_value(sim, near, "hp") == 80.0, "Fast shot must hit nearest target despite insertion order")
	_expect(_value(sim, far, "hp") == 100.0, "Single-hit shot must stop after nearest target")
	_expect(_value(sim, ally, "hp") == 100.0, "Shots must ignore their own faction")
	_expect(_value(sim, other_lane, "hp") == 100.0, "Straight shots must stay within lane")
	_expect(sim.get_projectile(shot).is_empty(), "Spent shot must be removed")
	_expect(_count(events, "projectile_hit") == 1, "One impact must produce one hit event")
	sim.clear()
	var left: int = sim.add_unit(0, Vector2(3.0, 0.0), 100.0)
	sim.add_projectile(1, Vector2(8.0, 0.0), Vector2(-600.0, 0.0), 25.0)
	sim.advance(LaneSimulator.FIXED_STEP)
	_expect(_value(sim, left, "hp") == 75.0, "Leftward swept shots must hit defenders")


func _test_piercing_and_armor() -> void:
	var sim: LaneSimulator = SIMULATOR.new()
	var armored: int = sim.add_unit(1, Vector2(1.0, 0.0), 50.0, 15.0)
	var rear: int = sim.add_unit(1, Vector2(2.0, 0.0), 50.0)
	var shot: int = sim.add_projectile(0, Vector2.ZERO, Vector2(30.0, 0.0), 20.0, -1)
	sim.advance(0.15)
	_expect(_value(sim, armored, "hp") == 45.0, "Armor overflow must damage body exactly once")
	_expect(_value(sim, armored, "armor") == 0.0, "Armor must be consumed before body")
	_expect(_value(sim, rear, "hp") == 30.0, "Piercing shot must hit later targets")
	_expect(not sim.get_projectile(shot).is_empty(), "Infinite piercing shot must survive impacts")
	sim.clear()
	var first: int = sim.add_unit(1, Vector2(2.0, 0.0), 10.0)
	var second: int = sim.add_unit(1, Vector2(2.0, 0.0), 10.0)
	sim.add_projectile(0, Vector2.ZERO, Vector2(600.0, 0.0), 20.0)
	var events: Array[Dictionary] = sim.advance(LaneSimulator.FIXED_STEP)
	_expect(sim.get_unit(first).is_empty() and not sim.get_unit(second).is_empty(), "Equal hit times must use lowest entity ID")
	_expect(_count(events, "unit_died") == 1, "Death must be reported exactly once")


func _test_diagonal_and_relative_motion() -> void:
	var sim: LaneSimulator = SIMULATOR.new()
	var target: int = sim.add_unit(1, Vector2(2.0, 2.0), 100.0)
	sim.add_projectile(0, Vector2.ZERO, Vector2(240.0, 240.0), 17.0)
	sim.advance(LaneSimulator.FIXED_STEP)
	_expect(_value(sim, target, "hp") == 83.0, "Diagonal shot must sweep across lanes")
	sim.clear()
	var moving: int = sim.add_unit(1, Vector2(4.0, 0.0), 100.0, 0.0, -240.0)
	sim.add_projectile(0, Vector2.ZERO, Vector2(240.0, 0.0), 19.0)
	sim.advance(LaneSimulator.FIXED_STEP)
	_expect(_value(sim, moving, "hp") == 81.0, "Relative sweep must detect a target crossing the shot")


func _test_splash() -> void:
	var sim: LaneSimulator = SIMULATOR.new()
	var primary: int = sim.add_unit(1, Vector2(2.0, 1.0), 100.0)
	var neighbor: int = sim.add_unit(1, Vector2(2.0, 2.0), 100.0)
	var distant: int = sim.add_unit(1, Vector2(4.0, 1.0), 100.0)
	var ally: int = sim.add_unit(0, Vector2(2.0, 2.0), 100.0)
	sim.add_projectile(0, Vector2(0.0, 1.0), Vector2(240.0, 0.0), 20.0, 1, 1.2, 0.5)
	sim.advance(LaneSimulator.FIXED_STEP)
	_expect(_value(sim, primary, "hp") == 80.0, "Splash must not double damage primary target")
	_expect(_value(sim, neighbor, "hp") == 90.0, "Splash must reach nearby lanes")
	_expect(_value(sim, distant, "hp") == 100.0, "Splash must respect circular range")
	_expect(_value(sim, ally, "hp") == 100.0, "Splash must respect faction")


func _test_timeline() -> void:
	var sim: LaneSimulator = SIMULATOR.new()
	sim.add_unit(1, Vector2(2, 0), 10.0)
	var rear: int = sim.add_unit(1, Vector2(3, 0), 30.0)
	sim.add_projectile(0, Vector2.ZERO, Vector2(240, 0), 20.0)
	var fast: int = sim.add_projectile(0, Vector2.ZERO, Vector2(480, 0), 10.0)
	var events: Array[Dictionary] = sim.advance(LaneSimulator.FIXED_STEP)
	_expect(_value(sim, rear, "hp") == 10.0, "Earlier kill frees slower shot for second target")
	var first_id: int = events[0]["entity_id"] if not events.is_empty() else -1
	_expect(first_id == fast, "Resolve by impact time")
	sim.clear()
	_expect(_count(events, "projectile_hit") == 2, "Clear must preserve returned events")
	sim.add_unit(1, Vector2(2, 0), 10.0)
	var neighbor: int = sim.add_unit(1, Vector2(0, 1), 30.0, 0.0, 240.0)
	sim.add_projectile(0, Vector2.ZERO, Vector2(240, 0), 10.0, 1, 1.1, 0.5)
	sim.advance(LaneSimulator.FIXED_STEP)
	_expect(_value(sim, neighbor, "hp") == 25.0, "Splash samples positions at impact")
	sim.clear()
	sim.add_unit(1, Vector2(1, 0), 10.0, 0.0, -240.0)
	sim.add_projectile(0, Vector2.ZERO, Vector2(60, 0), 10.0)
	events = sim.advance(LaneSimulator.FIXED_STEP)
	_expect(_count(events, "unit_died") == 1 and _count(events, "unit_exited") == 0,
			"Lethal impact before crossing the boundary prevents exit")
	sim.clear()
	var plant: int = sim.add_unit(0, Vector2.ZERO, 10.0)
	sim.add_unit(1, Vector2(2, 0), 10.0, 0.0, -240.0, 0.25, 600.0)
	sim.add_projectile(0, Vector2.ZERO, Vector2(120, 0), 10.0)
	events = sim.advance(LaneSimulator.FIXED_STEP)
	_expect(_value(sim, plant, "hp") == 10.0, "Earlier projectile prevents contact damage")
	var impact: Vector2 = events[0]["position"] if not events.is_empty() else Vector2.ZERO
	_expect(impact.is_equal_approx(Vector2(7.0 / 12.0, 0)),
			"Blocked units move at full speed up to contact")
	_expect(not sim.has_target(Vector2i.ZERO, 0), "Dead targets leave lane index")


func _test_movement_and_reset() -> void:
	var sim: LaneSimulator = SIMULATOR.new()
	var defender: int = sim.add_unit(0, Vector2(2.0, 0.0), 100.0)
	var attacker: int = sim.add_unit(1, Vector2(4.0, 0.0), 100.0, 0.0, -4.0, 0.25, 10.0)
	sim.advance(1.0)
	var attacker_position: Vector2 = sim.get_unit(attacker)["position"]
	_expect(is_equal_approx(attacker_position.x, 2.5), "Contact movement must stop at opposing hitbox")
	_expect(_value(sim, defender, "hp") < 100.0, "Contact attacker must damage blocker")
	_expect(not sim.configure(0, 5), "Invalid geometry must fail")
	_expect(not sim.get_unit(defender).is_empty(), "Invalid configure must preserve state")
	_expect(sim.add_unit(1, Vector2(0.0, 0.5), 10.0) == -1, "Units must use valid integer lanes")
	_expect(sim.add_unit(1, Vector2.ZERO, NAN) == -1, "Nonfinite health must be rejected")
	_expect(sim.add_projectile(0, Vector2.ZERO, Vector2.ZERO, 1.0, 0) == -1, "Invalid hit limit must fail")
	sim.advance(NAN)
	sim.advance(1.0e308)
	sim.advance(-1.0)
	_expect(not sim.get_unit(defender).is_empty(), "Invalid delta must preserve entities")
	sim.clear()
	var next: int = sim.add_unit(0, Vector2.ZERO, 10.0, 0.0, 0.0, 0.25, 10.0)
	var remote: int = sim.add_unit(1, Vector2(6.0, 0.0), 10.0)
	sim.advance(0.1)
	_expect(_value(sim, remote, "hp") == 10.0, "Stationary contact damage must respect distance")
	_expect(next > attacker and sim.get_unit(defender).is_empty(), "Reset must invalidate old entity IDs")
	_expect(sim.remove_unit(remote) and not sim.remove_unit(remote), "Removal must be safe to retry")


func _test_fixed_steps() -> void:
	var whole: LaneSimulator = SIMULATOR.new()
	var split: LaneSimulator = SIMULATOR.new()
	var whole_id: int = whole.add_unit(1, Vector2(8.0, 0.0), 10.0, 0.0, -1.0)
	var split_id: int = split.add_unit(1, Vector2(8.0, 0.0), 10.0, 0.0, -1.0)
	whole.advance(0.5)
	for index: int in range(60):
		split.advance(1.0 / 120.0)
	_expect(whole.get_unit(whole_id) == split.get_unit(split_id), "Fixed steps must be independent of frame chunking")
	var snapshot: Dictionary = whole.get_unit(whole_id)
	snapshot["hp"] = 0.0
	_expect(_value(whole, whole_id, "hp") == 10.0, "Snapshots must not expose mutable simulation state")
	whole.clear()
	whole.add_unit(1, Vector2(-0.99, 0.0), 10.0, 0.0, -2.0)
	var events: Array[Dictionary] = whole.advance(1.0)
	_expect(_count(events, "unit_exited") == 1, "Boundary exit must be reported exactly once")


func _count(events: Array[Dictionary], type: String) -> int:
	var result: int = 0
	for event: Dictionary in events:
		if event.get("type") == type:
			result += 1
	return result


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _value(sim: LaneSimulator, id: int, key: String) -> float:
	var result: float = sim.get_unit(id).get(key, -1.0)
	return result
