extends SceneTree

## Synthetic scheduler checks only. Uses the existing class cache; no import needed:
## godot --headless --path pvz_fusion_godot --script res://tests/validate_wave_manager.gd
const Manager = preload("res://scripts/gameplay/wave_manager.gd")

var _failures: Array[String] = []
var _checks: int = 0


func _initialize() -> void:
	_test_timing()
	_test_frame_boundaries()
	_test_overlap_and_advance()
	_test_ordering()
	_test_lanes_and_partitioning()
	_test_lifecycle()
	_test_validation()
	_test_callbacks()
	_test_physics_opt_in()
	for failure: String in _failures:
		push_error(failure)
	print("WaveManager: %d checks, %d failures" % [_checks, _failures.size()])
	quit(0 if _failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _entry(id: String, count: int = 1, lane: int = -1, delay: float = 0.0, interval: float = 0.0) -> SpawnEntry:
	var entry: SpawnEntry = SpawnEntry.new()
	entry.zombie_id = id
	entry.count = count
	entry.lane = lane
	entry.delay_offset = delay
	entry.spawn_interval = interval
	return entry


func _wave(index: int, entries: Array[SpawnEntry], duration: float = 0.0, flag: bool = false) -> WaveData:
	var wave: WaveData = WaveData.new()
	wave.wave_index = index
	wave.spawns = entries
	wave.delay_seconds = duration
	wave.is_flag_wave = flag
	return wave


func _level(waves: Array[WaveData], first: float = 0.0, maximum: float = 2.0, flag_delay: float = 0.75) -> LevelData:
	var level: LevelData = LevelData.new()
	level.spawn_timeline = waves
	level.wave_count = waves.size()
	level.first_wave_delay = first
	level.wave_max_interval = maximum
	level.flag_wave_delay = flag_delay
	level.lane_count = 3
	return level


func _trace(manager: Manager) -> Array[Array]:
	var events: Array[Array] = []
	manager.wave_activated.connect(func(index: int, total: int, flag: bool) -> void:
		events.append(["wave", manager.get_elapsed_time(), index, total, flag]))
	manager.spawn_requested.connect(func(id: String, lane: int, index: int) -> void:
		events.append(["spawn", manager.get_elapsed_time(), id, lane, index]))
	manager.schedule_finished.connect(func() -> void:
		events.append(["done", manager.get_elapsed_time()]))
	return events


func _test_timing() -> void:
	var manager: Manager = Manager.new()
	var events: Array[Array] = _trace(manager)
	var level: LevelData = _level([
		_wave(1, [_entry("synthetic_a", 3, 2, 0.5, 0.25)], 1.5),
		_wave(2, [_entry("synthetic_b", 2, 0)], 0.0, true),
		_wave(3, [_entry("synthetic_c", 1, 1, 0.25)]),
	], 0.5)
	_check(manager.start(level), "Synthetic timing level starts")
	_check(events.is_empty(), "start emits no signals")
	_check(not manager.advance_wave(), "Cannot bypass first delay")
	manager.tick(0.25)
	_check(events.is_empty(), "First delay respected")
	manager.tick(0.25)
	_check(events == [["wave", 0.5, 1, 3, false]], "First activation boundary and signal payload")
	manager.tick(20.0)
	var expected: Array[Array] = [
		["wave", 0.5, 1, 3, false],
		["spawn", 1.0, "synthetic_a", 2, 1],
		["spawn", 1.25, "synthetic_a", 2, 1],
		["spawn", 1.5, "synthetic_a", 2, 1],
		["wave", 2.0, 2, 3, true],
		["spawn", 2.75, "synthetic_b", 0, 2],
		["spawn", 2.75, "synthetic_b", 0, 2],
		["wave", 4.0, 3, 3, false],
		["spawn", 4.25, "synthetic_c", 1, 3],
		["done", 4.25],
	]
	_check(events == expected, "Count/interval/delay, flag offset, duration override and inherited maximum")
	_check(not manager.is_running(), "Stops after last queued spawn without waiting for enemy clear")
	manager.tick(100.0)
	_check(events == expected, "Completion emitted exactly once")
	manager.free()


func _test_frame_boundaries() -> void:
	var manager: Manager = Manager.new()
	var events: Array[Array] = _trace(manager)
	var level: LevelData = _level([_wave(1, [
		_entry("repeat", 3, 0, 0.0, 0.5), _entry("tie", 1, 1, 0.5)])], 5.0)
	_check(manager.start(level), "Start fixed-step schedule")
	for frame: int in range(299):
		manager.tick(1.0 / 60.0)
	_check(events.is_empty(), "No early spawn")
	manager.tick(1.0 / 60.0)
	_check(events.size() == 2, "Spawn on frame 300 despite floating point drift")
	manager.tick(0.5)
	_check(events.size() == 4 and events[2] == ["spawn", 5.5, "repeat", 0, 1]
			and events[3] == ["spawn", 5.5, "tie", 1, 1], "Repeat preserves entry order")
	manager.stop()
	events.clear()
	_check(manager.start(_level([_wave(1, [_entry("many", 1000000, 0, 0.0, 1.0)])])),
			"Large groups need only one pending cursor")
	manager.tick(1.0)
	_check(events.size() == 3 and manager.is_running(), "Only due repetitions emitted")
	manager.free()


func _test_overlap_and_advance() -> void:
	var manager: Manager = Manager.new()
	var events: Array[Array] = _trace(manager)
	_check(manager.start(_level([
		_wave(1, [_entry("old", 2, 0, 2.0, 1.0)]),
		_wave(2, [_entry("new", 1, 1)]),
	])), "Overlap fixture starts")
	manager.tick(0.0)
	manager.tick(0.5)
	_check(manager.advance_wave(), "Explicit caller advance accepted")
	_check(events.size() == 1, "Explicit advance waits for tick")
	manager.tick(0.0)
	_check(not manager.advance_wave(), "Cannot advance beyond final wave")
	manager.tick(5.0)
	_check(events == [
		["wave", 0.0, 1, 2, false], ["wave", 0.5, 2, 2, false],
		["spawn", 0.5, "new", 1, 2], ["spawn", 2.0, "old", 0, 1],
		["spawn", 3.0, "old", 0, 1], ["done", 3.0],
	], "Explicit advance retains all delayed spawns from older wave")
	events.clear()
	_check(manager.start(_level([
		_wave(1, [_entry("tie_old", 1, 0, 1.0), _entry("late", 1, 0, 3.0)], 1.0),
		_wave(2, [_entry("tie_new", 1, 1)]),
	])), "Automatic overlap fixture starts")
	manager.tick(4.0)
	_check(events == [
		["wave", 0.0, 1, 2, false], ["spawn", 1.0, "tie_old", 0, 1],
		["wave", 1.0, 2, 2, false], ["spawn", 1.0, "tie_new", 1, 2],
		["spawn", 3.0, "late", 0, 1], ["done", 3.0],
	], "Maximum-duration overlap, tie ordering, and completion waits for old queue")
	manager.free()


func _test_ordering() -> void:
	var manager: Manager = Manager.new()
	var events: Array[Array] = _trace(manager)
	var level: LevelData = _level([
		_wave(1, [_entry("later", 1, -1, 1.0), _entry("earlier", 1, -1, 0.25),
			_entry("tie_a", 2, -1, 0.5), _entry("tie_b", 1, -1, 0.5)]),
	])
	level.lane_count = 1
	_check(manager.start(level), "Single-lane unordered fixture starts")
	manager.tick(2.0)
	_check(events == [
		["wave", 0.0, 1, 1, false], ["spawn", 0.25, "earlier", 0, 1],
		["spawn", 0.5, "tie_a", 0, 1], ["spawn", 0.5, "tie_a", 0, 1],
		["spawn", 0.5, "tie_b", 0, 1], ["spawn", 1.0, "later", 0, 1], ["done", 1.0],
	], "Sort by due time then entry/repetition order; single dynamic lane supported")
	events.clear()
	_check(manager.start(_level([
		_wave(1, [_entry("flag_late", 1, 0)], 0.5, true),
		_wave(2, [_entry("following", 1, 1)]),
	])), "Flag overlap fixture starts")
	manager.tick(2.0)
	_check(events == [
		["wave", 0.0, 1, 2, true], ["wave", 0.5, 2, 2, false],
		["spawn", 0.5, "following", 1, 2], ["spawn", 0.75, "flag_late", 0, 1], ["done", 0.75],
	], "Flag delay survives overlap; max duration measured from activation")
	manager.free()


func _test_lanes_and_partitioning() -> void:
	var level: LevelData = _level([
		_wave(1, [_entry("fixed", 2, 0), _entry("dynamic", 7, -1, 0.25, 0.25)], 0.75),
		_wave(2, [_entry("tail", 3, -1, 0.25)]),
	], 0.25)
	var large: Manager = Manager.new()
	var small: Manager = Manager.new()
	var large_events: Array[Array] = _trace(large)
	var small_events: Array[Array] = _trace(small)
	_check(large.start(level) and small.start(level), "Partition fixtures start")
	large.tick(8.0)
	for step: int in range(32):
		small.tick(0.25)
	_check(large_events == small_events, "Large and small ticks produce identical ordered events and times")
	var counts: Array[int] = [0, 0, 0]
	var dynamic_lanes: Array[int] = []
	for event: Array in large_events:
		if event[0] == "spawn":
			var lane: int = event[3]
			_check(lane >= 0 and lane < 3, "All generated lanes in range")
			if event[2] != "fixed":
				var minimum: int = counts.min()
				_check(counts[lane] == minimum, "Dynamic spawn chooses current minimum including fixed spawns")
				dynamic_lanes.append(lane)
			counts[lane] += 1
	_check(dynamic_lanes.slice(0, 4) == [1, 2, 1, 2], "Round-robin minimum ties are deterministic")
	_check(counts == [4, 4, 4], "Lane balance persists across overlapping waves")
	var original: Array[Array] = large_events.duplicate(true)
	large_events.clear()
	_check(large.start(level), "Completed schedule restarts")
	large.tick(8.0)
	_check(large_events == original, "Restart resets lanes and scheduling deterministically")
	large.free()
	small.free()


func _test_lifecycle() -> void:
	var manager: Manager = Manager.new()
	var events: Array[Array] = _trace(manager)
	var level: LevelData = _level([_wave(1, [_entry("snapshot", 1, 0, 1.0)])])
	_check(manager.start(level), "Snapshot fixture starts")
	level.spawn_timeline[0].spawns[0].zombie_id = "mutated"
	level.spawn_timeline[0].spawns[0].delay_offset = 50.0
	level.spawn_timeline.clear()
	level.first_wave_delay = 50.0
	manager.tick(1.0)
	_check(events == [["wave", 0.0, 1, 1, false], ["spawn", 1.0, "snapshot", 0, 1], ["done", 1.0]], "Running snapshot isolated from caller resource mutation")
	events.clear()
	_check(manager.start(_level([_wave(1, [_entry("cancelled", 2, 0, 1.0, 1.0)])])), "Stop fixture starts")
	manager.tick(0.0)
	manager.stop()
	manager.stop()
	manager.tick(10.0)
	_check(events == [["wave", 0.0, 1, 1, false]], "Idempotent stop cancels pending spawns without completion")
	manager.reset()
	_check(not manager.is_running() and manager.get_current_wave_index() == 0 and manager.get_elapsed_time() == 0.0, "Reset clears progress")
	events.clear()
	_check(manager.start(_level([])), "Empty timeline accepted")
	manager.tick(0.0)
	manager.tick(0.0)
	_check(events == [["done", 0.0]], "Empty timeline finishes once")
	events.clear()
	_check(manager.start(_level([_wave(1, [], 0.5), _wave(2, [], 0.0, true)], 0.25)), "Empty waves accepted")
	manager.tick(8.0)
	_check(events == [["wave", 0.25, 1, 2, false], ["wave", 0.75, 2, 2, true], ["done", 0.75]], "Empty waves still activate at max duration and complete")
	events.clear()
	_check(manager.start(_level([_wave(1, [_entry("first_flag", 1, 0)], 0.0, true)], 0.5)), "First flag fixture starts")
	manager.tick(2.0)
	_check(events == [["wave", 0.5, 1, 1, true], ["spawn", 1.25, "first_flag", 0, 1], ["done", 1.25]], "First-wave delay and flag delay compose")
	manager.free()


func _test_validation() -> void:
	var manager: Manager = Manager.new()
	var events: Array[Array] = _trace(manager)
	_check(manager.start(_level([_wave(1, [_entry("preserved", 1, 0)])], 0.5)), "Transactional fixture starts")
	_check(not manager.start(null), "Null level rejected")
	var level_cases: Array[Array] = [
		["lane_count", 0], ["lane_count", -1], ["wave_count", 2],
		["first_wave_delay", -1.0], ["first_wave_delay", NAN], ["first_wave_delay", INF],
		["flag_wave_delay", -1.0], ["flag_wave_delay", NAN], ["flag_wave_delay", INF],
		["wave_max_interval", 0.0], ["wave_max_interval", -1.0],
		["wave_max_interval", NAN], ["wave_max_interval", INF],
	]
	for item: Array in level_cases:
		var bad: LevelData = _level([_wave(1, [_entry("invalid")])])
		bad.set(StringName(str(item[0])), item[1])
		_check(not manager.start(bad), "Reject invalid level field %s = %s" % item)
	var wave_cases: Array[Array] = [["wave_index", 2], ["delay_seconds", -1.0], ["delay_seconds", NAN], ["delay_seconds", INF]]
	for item: Array in wave_cases:
		var bad_wave: WaveData = _wave(1, [])
		bad_wave.set(StringName(str(item[0])), item[1])
		_check(not manager.start(_level([bad_wave])), "Reject invalid wave field %s = %s" % item)
	var entry_cases: Array[Array] = [
		["zombie_id", "  "], ["count", 0], ["count", -1], ["lane", -2], ["lane", 3],
		["delay_offset", -1.0], ["delay_offset", NAN], ["delay_offset", INF],
		["spawn_interval", -1.0], ["spawn_interval", NAN], ["spawn_interval", INF],
	]
	for item: Array in entry_cases:
		var bad_entry: SpawnEntry = _entry("invalid")
		bad_entry.set(StringName(str(item[0])), item[1])
		_check(not manager.start(_level([_wave(1, [bad_entry])])), "Reject invalid spawn field %s = %s" % item)
	_check(not manager.start(_level([null])), "Null wave rejected")
	_check(not manager.start(_level([_wave(1, [null])])), "Null entry rejected")
	_check(not manager.start(_level([_wave(1, [_entry("overflow", 3, 0, 0.0, 1.0e308)])])), "Overflowing spawn offset rejected")
	_check(not manager.start(_level([_wave(1, []), _wave(2, [])], 1.0e308, 1.0e308)), "Overflowing schedule horizon rejected")
	for delta: float in [-0.5, NAN, INF, -INF]:
		manager.tick(delta)
	_check(manager.is_running() and manager.get_elapsed_time() == 0.0 and events.is_empty(), "Invalid starts and deltas preserve previous run")
	manager.tick(0.5)
	_check(events == [["wave", 0.5, 1, 1, false], ["spawn", 0.5, "preserved", 0, 1], ["done", 0.5]], "Previous schedule remains executable after failed starts")
	_check(manager.start(_level([_wave(1, [])], 1.5e308)), "Large finite delay accepted")
	manager.tick(1.0e308)
	manager.tick(1.0e308)
	_check(manager.is_running() and manager.get_elapsed_time() == 1.0e308, "Overflowing delta sum rejected without moving time")
	manager.free()


func _test_callbacks() -> void:
	var manager: Manager = Manager.new()
	var events: Array[Array] = _trace(manager)
	var stop_on_wave: Callable = func(_index: int, _total: int, _flag: bool) -> void:
		manager.stop()
	manager.wave_activated.connect(stop_on_wave)
	_check(manager.start(_level([_wave(1, [_entry("cancelled")])])), "Activation callback fixture starts")
	manager.tick(10.0)
	_check(events == [["wave", 0.0, 1, 1, false]], "Stop from activation prevents spawns and completion")
	manager.wave_activated.disconnect(stop_on_wave)
	events.clear()
	var restart: Callable = func(id: String, _lane: int, _index: int) -> void:
		if id == "replace":
			_check(manager.start(_level([_wave(1, [_entry("replacement", 1, 2)])])), "Restart inside spawn callback succeeds")
			manager.tick(100.0)
	manager.spawn_requested.connect(restart)
	_check(manager.start(_level([_wave(1, [_entry("replace", 3, 0)])])), "Spawn callback fixture starts")
	manager.tick(10.0)
	_check(events == [["wave", 0.0, 1, 1, false], ["spawn", 0.0, "replace", 0, 1]], "Restart cancels old tick; nested tick ignored")
	manager.tick(0.0)
	_check(events.slice(2) == [["wave", 0.0, 1, 1, false], ["spawn", 0.0, "replacement", 2, 1], ["done", 0.0]], "Restarted schedule runs on next tick")
	manager.spawn_requested.disconnect(restart)
	events.clear()
	var reset_on_spawn: Callable = func(_id: String, _lane: int, _index: int) -> void:
		manager.reset()
	manager.spawn_requested.connect(reset_on_spawn)
	_check(manager.start(_level([_wave(1, [_entry("reset", 3)])])), "Reset callback fixture starts")
	manager.tick(10.0)
	_check(events.size() == 2 and not manager.is_running() and manager.get_current_wave_index() == 0, "Reset during spawn halts safely")
	manager.spawn_requested.disconnect(reset_on_spawn)
	events.clear()
	var advance: Callable = func(index: int, _total: int, _flag: bool) -> void:
		if index == 1:
			_check(manager.advance_wave(), "Advance inside activation succeeds")
	manager.wave_activated.connect(advance)
	_check(manager.start(_level([_wave(1, [_entry("one", 1, 0)]), _wave(2, [_entry("two", 1, 1)])])), "Advance callback fixture starts")
	manager.tick(0.0)
	_check(events == [
		["wave", 0.0, 1, 2, false], ["spawn", 0.0, "one", 0, 1],
		["wave", 0.0, 2, 2, false], ["spawn", 0.0, "two", 1, 2], ["done", 0.0],
	], "Reentrant advance preserves tie ordering")
	manager.wave_activated.disconnect(advance)
	events.clear()
	var restart_on_finish: Callable = func() -> void:
		_check(manager.start(_level([_wave(1, [_entry("after_finish", 1, 0)])])), "Restart inside completion succeeds")
	manager.schedule_finished.connect(restart_on_finish, CONNECT_ONE_SHOT)
	_check(manager.start(_level([])), "Completion callback fixture starts")
	manager.tick(10.0)
	_check(events == [["done", 0.0]] and manager.is_running(), "Completion restart does not consume previous tick remainder")
	manager.tick(0.0)
	_check(events.size() == 4 and not manager.is_running(), "Completion restart finishes normally on next tick")
	manager.free()


func _test_physics_opt_in() -> void:
	var manager: Manager = Manager.new()
	var events: Array[Array] = _trace(manager)
	_check(not manager.automatic_tick and not manager.is_physics_processing(), "Physics ticking disabled by default")
	_check(manager.start(_level([_wave(1, [_entry("physics", 1, 0)])], 0.5)), "Physics fixture starts")
	manager._physics_process(1.0)
	_check(events.is_empty() and manager.get_elapsed_time() == 0.0, "Disabled physics callback does not advance time")
	manager.automatic_tick = true
	_check(manager.is_physics_processing(), "Physics opt-in enables processing")
	manager._physics_process(0.5)
	_check(events.size() == 3 and not manager.is_running(), "Enabled physics callback drives scheduler")
	manager.automatic_tick = false
	_check(not manager.is_physics_processing(), "Physics opt-out disables processing")
	manager.free()
