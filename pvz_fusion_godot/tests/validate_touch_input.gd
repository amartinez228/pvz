extends SceneTree

const CONTROLLER: GDScript = preload("res://scripts/gameplay/touch_input_controller.gd")

var _failures: Array[String] = []
var _releases: Array[Dictionary] = []
var _starts: Array[Vector2i] = []
var _moves: Array[Vector2i] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_layout()
	var input: TouchInputController = CONTROLLER.new()
	root.add_child(input)
	input.grid = LawnGrid.new()
	input.pointer_released.connect(_on_release)
	_expect(not input.begin_pointer(0, Vector2(-1.0, 0.0)), "Outside press must be ignored")
	_expect(input.begin_pointer(2, Vector2(1.5, 2.5)), "First finger must capture pointer")
	_expect(not input.begin_pointer(3, Vector2.ONE), "Second finger must not replace capture")
	_expect(not input.move_pointer(3, Vector2.ONE), "Second finger motion must be ignored")
	_expect(not input.end_pointer(3, Vector2.ONE), "Second finger release must be ignored")
	_expect(input.move_pointer(2, Vector2(3.5, 2.5)), "Captured pointer must move")
	_expect(input.end_pointer(2, Vector2(3.5, 2.5)), "Captured pointer must release")
	_expect_release(1, Vector2i(3, 2), Vector2(3.5, 2.5), false)
	_expect(not input.end_pointer(2, Vector2.ONE), "Duplicate release must be ignored")
	input.begin_pointer(-1, Vector2.ONE)
	input.end_pointer(-1, Vector2(-1.0, -1.0))
	_expect_release(2, LawnGrid.INVALID_CELL, Vector2(-1, -1), true)
	input.begin_pointer(0, Vector2.ONE)
	input.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_expect_release(3, Vector2i(1, 1), Vector2.ONE, true)
	_expect(input.begin_pointer(0, Vector2.ONE), "Cancellation must allow a new capture")
	input.cancel_pointer()
	input.cancel_pointer()
	_expect(_releases.size() == 4, "Cancellation must emit at most once")
	_expect(not input.begin_pointer(-2, Vector2.ONE), "Reserved pointer cannot capture")
	_expect(not input.begin_pointer(0, Vector2.INF), "Invalid press cannot capture")
	input.begin_pointer(0, Vector2.ONE)
	_expect(not input.move_pointer(0, Vector2.INF), "Invalid motion must be ignored")
	input.end_pointer(0, Vector2.INF)
	_expect_release(5, LawnGrid.INVALID_CELL, Vector2.ONE, true)
	_test_routing(input)
	input.free()
	if _failures.is_empty():
		print("ALL TOUCH INPUT CHECKS PASSED")
		quit(0)
	else:
		for failure: String in _failures:
			push_error(failure)
		quit(1)


func _test_layout() -> void:
	var identity: Transform2D = Transform2D.IDENTITY
	_check_layout(Vector2(2560, 1080), identity, Rect2(), 1.0, Vector2(320, 0))
	_check_layout(Vector2(960, 1280), identity, Rect2(), 0.5, Vector2(0, 370))
	_check_layout(Vector2(3840, 2160), identity, Rect2(), 2.0, Vector2.ZERO)
	var screen: Transform2D = Transform2D(Vector2(2, 0), Vector2(0, 2), Vector2(100, 50))
	# Pixel bounds map to (120, 60) with 1440 x 900 available in the viewport.
	_check_layout(Vector2(1920, 1080), screen, Rect2(340, 170, 2880, 1800), 0.75, Vector2(120, 105))
	_check_layout(Vector2(1920, 1080), screen, Rect2(0, 230, 4200, 1620), 0.75, Vector2(240, 90))
	_check_layout(Vector2(960, 540), screen, Rect2(3000, 0, 100, 100), 0.5, Vector2.ZERO)
	_check_layout(Vector2(960, 540), identity.scaled(Vector2.ZERO), Rect2(1, 1, 10, 10), 0.5, Vector2.ZERO)
	_check_layout(Vector2.ZERO, identity, Rect2(), 1.0, Vector2.ZERO)


func _check_layout(size: Vector2, screen: Transform2D, safe: Rect2, factor: float, offset: Vector2) -> void:
	var result: Transform2D = TouchInputController.safe_layout(size, screen, safe)
	var expected: Transform2D = Transform2D(Vector2(factor, 0), Vector2(0, factor), offset)
	_expect(result.is_equal_approx(expected), "Layout for %s / %s: expected %s, got %s" % [size, safe, expected, result])


func _test_routing(input: TouchInputController) -> void:
	_releases.clear()
	input.pointer_started.connect(func(cell: Vector2i, _pos: Vector2) -> void: _starts.append(cell))
	input.pointer_moved.connect(func(cell: Vector2i, _pos: Vector2) -> void: _moves.append(cell))
	input.position = Vector2(10, 10)
	input.scale = Vector2(10, 10)
	var start: Vector2 = Vector2(25, 35)
	var target: Vector2 = Vector2(45, 35)
	var ui: Control = Control.new()
	ui.position = Vector2(40, 30)
	ui.size = Vector2(10, 10)
	ui.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(ui)
	root.push_input(_mouse(target, true), true)
	root.push_input(_mouse(target, false), true)
	var emulated: InputEventScreenTouch = _touch(0, start, true)
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	root.push_input(emulated, true)
	_expect(_starts.is_empty(), "UI and emulated presses must not reach the board")

	root.push_input(_mouse(start, true), true)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = target
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	root.push_input(_mouse(target, false), true)
	_expect(_starts == [Vector2i(1, 2)] and _moves == [Vector2i(3, 2)], "Mouse capture must track motion over UI")
	_expect_release(1, Vector2i(3, 2), Vector2(3.5, 2.5), false)
	ui.free()

	root.push_input(_touch(2, start, true), true)
	root.push_input(_touch(3, target, true), true)
	root.push_input(_touch(3, target, false), true)
	root.push_input(_mouse(target, false), true)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = 2
	drag.position = target
	root.push_input(drag, true)
	_expect(_starts.size() == 2 and _moves.size() == 2 and _releases.size() == 1, "Only the captured finger may drag or release")
	var aborted: InputEventScreenTouch = _touch(2, target, false)
	aborted.canceled = true
	root.push_input(aborted, true)
	_expect_release(2, Vector2i(3, 2), Vector2(3.5, 2.5), true)
	root.push_input(_mouse(start, true), true)
	var lost: InputEventMouseButton = _mouse(start, false)
	lost.canceled = true
	root.push_input(lost, true)
	_expect_release(3, Vector2i(1, 2), Vector2(1.5, 2.5), true)
	root.push_input(_touch(0, start, true), true)
	root.push_input(_touch(0, target, false), true)
	_expect_release(4, Vector2i(3, 2), Vector2(3.5, 2.5), false)
	root.push_input(_touch(0, start, true), true)
	input.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	root.push_input(_touch(0, target, false), true)
	_expect_release(5, Vector2i(1, 2), Vector2(1.5, 2.5), true)


func _touch(index: int, position: Vector2, pressed: bool) -> InputEventScreenTouch:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	return event


func _mouse(position: Vector2, pressed: bool) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = position
	event.pressed = pressed
	return event


func _expect_release(count: int, cell: Vector2i, position: Vector2, cancelled: bool) -> void:
	_expect(_releases.size() == count, "Expected %d releases, got %d" % [count, _releases.size()])
	if _releases.size() != count:
		return
	var actual: Dictionary = _releases[count - 1]
	var actual_cell: Vector2i = actual["cell"]
	var actual_position: Vector2 = actual["position"]
	var actual_cancelled: bool = actual["cancelled"]
	_expect(actual_cell == cell and actual_position.is_equal_approx(position) and actual_cancelled == cancelled,
		"Unexpected release %d: %s" % [count, actual])


func _on_release(cell: Vector2i, position: Vector2, cancelled: bool) -> void:
	_releases.append({"cell": cell, "position": position, "cancelled": cancelled})


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
