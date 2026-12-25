class_name WaveManager
extends Node

## Explicit spawn scheduler; indices are 1-based for waves and 0-based for lanes.
## Activation starts the max-duration clock. Flag delay offsets that wave's spawns,
## including the first wave. No HP, enemy-clear, budget or character rules are used.
signal spawn_requested(archetype_id: String, lane: int, wave_index: int)
signal wave_activated(index: int, total: int, is_flag: bool)
## All waves activated and all spawns emitted; this does not imply enemies are dead.
signal schedule_finished()

## Leave disabled when driving tick() manually. Enable for physics-driven simulation.
@export var automatic_tick: bool = false:
	set(value):
		automatic_tick = value
		set_physics_process(value)


class ScheduledSpawn:
	extends RefCounted
	var at: float = 0.0
	var archetype_id: String = ""
	var lane: int = -1
	var wave_index: int = 0
	var order: int = 0
	var first: float
	var interval: float
	var count: int
	var emitted: int = 0


class WavePlan:
	extends RefCounted
	var duration: float = 0.0
	var is_flag: bool = false
	var spawns: Array[ScheduledSpawn] = []


var _waves: Array[WavePlan] = []
var _queue: Array[ScheduledSpawn] = []
var _lane_counts: Array[int] = []
var _lane_cursor: int = 0
var _wave_index: int = 0
var _time: float = 0.0
var _next_activation: float = INF
var _running: bool = false
var _ticking: bool = false
var _generation: int = 0


func _init() -> void:
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	if automatic_tick:
		tick(delta)


## Snapshot validated scheduling fields. Failure preserves the previous run intact.
## No signals until tick(), even for zero delays or an empty timeline.
func start(level: LevelData) -> bool:
	if level == null or level.lane_count <= 0:
		return false
	if level.wave_count != level.spawn_timeline.size():
		return false
	if not _nonnegative_finite(level.first_wave_delay):
		return false
	if not _nonnegative_finite(level.flag_wave_delay):
		return false
	if not is_finite(level.wave_max_interval) or level.wave_max_interval <= 0.0:
		return false
	var plans: Array[WavePlan] = []
	var horizon: float = level.first_wave_delay
	var longest_offset: float = 0.0
	var order: int = 0
	for i: int in range(level.spawn_timeline.size()):
		var wave: WaveData = level.spawn_timeline[i]
		if wave == null or wave.wave_index != i + 1:
			return false
		if not _nonnegative_finite(wave.delay_seconds):
			return false
		var plan: WavePlan = WavePlan.new()
		plan.duration = level.get_effective_wave_max_delay(wave)
		plan.is_flag = wave.is_flag_wave
		var flag_delay: float = level.flag_wave_delay if plan.is_flag else 0.0
		for entry: SpawnEntry in wave.spawns:
			if entry == null or entry.zombie_id.strip_edges().is_empty() or entry.count < 1:
				return false
			if entry.lane < -1 or entry.lane >= level.lane_count:
				return false
			if not _nonnegative_finite(entry.delay_offset) or not _nonnegative_finite(entry.spawn_interval):
				return false
			var last_offset: float = flag_delay + entry.delay_offset + (entry.count - 1) * entry.spawn_interval
			if not is_finite(last_offset):
				return false
			longest_offset = maxf(longest_offset, last_offset)
			# Keep one cursor per entry, including large repeated groups.
			var spawn: ScheduledSpawn = ScheduledSpawn.new()
			spawn.at = flag_delay + entry.delay_offset
			spawn.interval = entry.spawn_interval
			spawn.count = entry.count
			spawn.archetype_id = entry.zombie_id
			spawn.lane = entry.lane
			spawn.wave_index = i + 1
			spawn.order = order
			order += 1
			plan.spawns.append(spawn)
		plans.append(plan)
		horizon += plan.duration
	if not is_finite(horizon + longest_offset):
		return false
	reset()
	_waves = plans
	_lane_counts.resize(level.lane_count)
	_lane_counts.fill(0)
	_next_activation = level.first_wave_delay if not _waves.is_empty() else INF
	_running = true
	return true


## Cancel all pending work without emitting schedule_finished(). Retains progress getters.
func stop() -> void:
	_generation += 1
	_running = false
	_queue.clear()
	_waves.clear()
	_lane_counts.clear()
	_next_activation = INF


## Return to idle; call start(level) to restart with fresh lane counts and time.
func reset() -> void:
	stop()
	_lane_cursor = 0
	_wave_index = 0
	_time = 0.0


func is_running() -> bool:
	return _running


func get_current_wave_index() -> int:
	return _wave_index


func get_elapsed_time() -> float:
	return _time


## Caller-determined clear: request the next activation at current simulation time.
## Drained by the next tick (tick(0) is valid). Never skips the first-wave delay.
## Older delayed spawns remain queued. Returns false before first/after last wave.
func advance_wave() -> bool:
	if not _running or _wave_index == 0 or _wave_index >= _waves.size():
		return false
	_next_activation = _time
	return true


## Returns seconds remaining until the next wave activates, or INF if none is pending.
func get_remaining_wave_time() -> float:
	if not _running or not is_finite(_next_activation):
		return INF
	return maxf(0.0, _next_activation - _time)


## Clamps the remaining countdown until the next non-final wave to at most max_remaining seconds.
## Used by PvZ Fusion's dynamic HP early-advance rule (e.g. clamp remaining timer to 1.8s).
func clamp_next_activation_delay(max_remaining: float) -> bool:
	if not _running or _wave_index == 0 or _wave_index >= _waves.size():
		return false
	if not _nonnegative_finite(max_remaining):
		return false
	var target: float = _time + max_remaining
	if not is_finite(target):
		return false
	if target < _next_activation:
		_next_activation = target
	return true


## Returns total wave count in the currently loaded schedule.
func get_total_waves() -> int:
	return _waves.size()


## Returns true if there are still queued zombie spawns pending emission.
func has_pending_spawns() -> bool:
	return not _queue.is_empty()


## Consume all due events chronologically, independent of tick size. Reject negative,
## non-finite/overflowing deltas and nested ticks without changing simulation state.
## Signal handlers may safely stop/reset/start or request advance_wave().
func tick(delta: float) -> void:
	if not _running or _ticking or not _nonnegative_finite(delta):
		return
	var target: float = _time + delta
	if not is_finite(target):
		return
	_ticking = true
	var generation: int = _generation
	while _running and generation == _generation:
		if _wave_index == _waves.size() and _queue.is_empty():
			stop()
			schedule_finished.emit()
			break
		var next_time: float = _next_activation
		if not _queue.is_empty():
			next_time = minf(next_time, _queue[-1].at)
		# Allow for rounding when a frame sequence lands on a deadline.
		if next_time > target and (delta == 0.0 or next_time - target > 1e-12 * maxf(1.0, target)):
			_time = maxf(_time, target)
			break
		_time = next_time
		# Already queued spawns win ties with activation; entry order breaks spawn ties.
		if not _queue.is_empty() and _queue[-1].at <= next_time:
			var spawn: ScheduledSpawn = _queue.pop_back() as ScheduledSpawn
			var lane: int = spawn.lane if spawn.lane >= 0 else _select_lane()
			_lane_counts[lane] += 1
			spawn.emitted += 1
			if spawn.emitted < spawn.count:
				spawn.at = spawn.first + spawn.emitted * spawn.interval
				_queue.insert(_queue.bsearch_custom(spawn, _spawn_later), spawn)
			spawn_requested.emit(spawn.archetype_id, lane, spawn.wave_index)
		else:
			_activate_wave()
	_ticking = false


func _activate_wave() -> void:
	var plan: WavePlan = _waves[_wave_index]
	_wave_index += 1
	for spawn: ScheduledSpawn in plan.spawns:
		spawn.at += _time
		spawn.first = spawn.at
		_queue.append(spawn)
	plan.spawns.clear()
	# Earliest first when popped from the back, without shifting pending spawns.
	_queue.sort_custom(_spawn_later)
	_next_activation = _time + plan.duration if _wave_index < _waves.size() else INF
	# Commit all state before callbacks, which may replace or cancel this run.
	wave_activated.emit(_wave_index, _waves.size(), plan.is_flag)


func _select_lane() -> int:
	# Cumulative emitted counts include fixed lanes, across waves. No live-enemy tracking.
	var minimum: int = _lane_counts.min()
	for offset: int in range(_lane_counts.size()):
		var lane: int = (_lane_cursor + offset) % _lane_counts.size()
		if _lane_counts[lane] == minimum:
			_lane_cursor = (lane + 1) % _lane_counts.size()
			return lane
	return 0


static func _spawn_later(a: ScheduledSpawn, b: ScheduledSpawn) -> bool:
	return a.at > b.at or (a.at == b.at and a.order > b.order)


static func _nonnegative_finite(value: float) -> bool:
	return is_finite(value) and value >= 0.0
