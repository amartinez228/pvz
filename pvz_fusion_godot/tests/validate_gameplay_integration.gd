extends SceneTree

## Synthetic host exercising the public boundaries between the four runtime systems.
var _sim: LaneSimulator = LaneSimulator.new()
var _grid: LawnGrid = LawnGrid.new()
var _scheduler: WaveManager = WaveManager.new()
var _input: TouchInputController = TouchInputController.new()
var _spawned_id: int = -1
var _placed_id: int = -1
var _finished: bool = false
var _failures: Array[String] = []


func _initialize() -> void:
	_input.grid = _grid
	_input.pointer_released.connect(_place)
	_scheduler.spawn_requested.connect(_spawn)
	_scheduler.schedule_finished.connect(_on_finished)
	var level: LevelData = LevelData.new()
	level.first_wave_delay = 0.0
	level.flag_wave_delay = 0.0
	level.wave_count = 1
	var wave: WaveData = WaveData.new()
	var entry: SpawnEntry = SpawnEntry.new()
	entry.zombie_id = "synthetic_target"
	entry.lane = 2
	wave.spawns.append(entry)
	level.spawn_timeline.append(wave)
	_expect(_scheduler.start(level), "Synthetic timeline must start")
	var center: Vector2 = _grid.cell_to_world(Vector2i(1, 2))
	_input.begin_pointer(0, center)
	_input.end_pointer(0, center)
	var placement_matches: bool = _placed_id > 0 and _grid.get_occupant(Vector2i(1, 2)) == _placed_id
	_expect(placement_matches,
		"Pointer release must place a model entity in the corresponding grid cell")
	_scheduler.tick(0.0)
	_expect(_finished and not _sim.get_unit(_spawned_id).is_empty(),
		"Schedule completion must remain distinct from combat completion")
	_sim.add_projectile(0, Vector2(1.0, 2.0), Vector2(600.0, 0.0), 40.0)
	var events: Array[Dictionary] = _sim.advance(LaneSimulator.FIXED_STEP)
	var deaths: int = 0
	for event: Dictionary in events:
		if event.get("type") == "unit_died":
			deaths += 1
	_expect(deaths == 1 and _sim.get_unit(_spawned_id).is_empty(),
		"A scheduled target must be hittable through the combat public API")
	_expect(not _sim.get_unit(_placed_id).is_empty(), "Placement must use the friendly faction")
	_grid.clear()
	_sim.clear()
	_scheduler.reset()
	_expect(_grid.get_occupant(Vector2i(1, 2)) == null and _sim.get_unit(_placed_id).is_empty(),
		"Host reset must clear board and combat state")
	_input.free()
	_scheduler.free()
	if _failures.is_empty():
		print("ALL GAMEPLAY INTEGRATION CHECKS PASSED")
		quit(0)
	else:
		for failure: String in _failures:
			push_error(failure)
		quit(1)


func _place(cell: Vector2i, _position: Vector2, cancelled: bool) -> void:
	if cancelled or _grid.get_occupant(cell) != null:
		return
	_placed_id = _sim.add_unit(0, Vector2(cell), 100.0)
	_grid.occupy(cell, _placed_id)


func _spawn(_archetype_id: String, lane: int, _wave_index: int) -> void:
	_spawned_id = _sim.add_unit(1, Vector2(6.0, lane), 30.0)


func _on_finished() -> void:
	_finished = true


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
