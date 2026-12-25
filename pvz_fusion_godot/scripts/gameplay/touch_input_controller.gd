class_name TouchInputController
extends Node2D

## Attach below the board. Grid bounds use this node's local coordinate space.
## UI controls get first refusal on presses via _unhandled_input. Once captured,
## motion/release are tracked even when the pointer moves over a UI control.
## Payload selection, placement rules and economy belong to the caller.

signal pointer_started(cell: Vector2i, local_position: Vector2)
signal pointer_moved(cell: Vector2i, local_position: Vector2)
signal pointer_released(cell: Vector2i, local_position: Vector2, cancelled: bool)
signal hover_moved(cell: Vector2i, local_position: Vector2)
signal right_clicked(local_position: Vector2)
signal off_grid_pressed(local_position: Vector2)

const NO_POINTER: int = -2
const MOUSE_POINTER: int = -1
const BOARD_SIZE: Vector2 = Vector2(1920.0, 1080.0)

var grid: LawnGrid = null
var _pointer: int = NO_POINTER
var _last_position: Vector2 = Vector2.ZERO


## Map the logical board into viewport coordinates. Screen insets are in pixels.
## Ignore unavailable or stale display bounds during resize and rotation.
static func safe_layout(viewport_size: Vector2, screen_transform: Transform2D, safe_pixels: Rect2) -> Transform2D:
	if not viewport_size.is_finite() or viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return Transform2D.IDENTITY
	var area: Rect2 = Rect2(Vector2.ZERO, viewport_size)
	if safe_pixels.has_area() and safe_pixels.is_finite() and screen_transform.is_finite() and screen_transform.determinant() != 0.0:
		var clipped: Rect2 = area.intersection(screen_transform.affine_inverse() * safe_pixels)
		if clipped.has_area():
			area = clipped
	var factor: float = minf(area.size.x / BOARD_SIZE.x, area.size.y / BOARD_SIZE.y)
	var offset: Vector2 = area.position + (area.size - BOARD_SIZE * factor) * 0.5
	return Transform2D(Vector2.RIGHT * factor, Vector2.DOWN * factor, offset)


func _unhandled_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.index >= 0 and touch.pressed and not touch.canceled:
			var local_pos: Vector2 = _to_local(touch.position)
			var was_idle: bool = (_pointer == NO_POINTER)
			if begin_pointer(touch.index, local_pos):
				get_viewport().set_input_as_handled()
			elif was_idle and grid != null and local_pos.is_finite() and grid.world_to_cell(local_pos) == LawnGrid.INVALID_CELL:
				off_grid_pressed.emit(local_pos)
	elif event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event
		if mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed and not mouse.canceled:
			var local_pos: Vector2 = _to_local(mouse.position)
			var was_idle: bool = (_pointer == NO_POINTER)
			if begin_pointer(MOUSE_POINTER, local_pos):
				get_viewport().set_input_as_handled()
			elif was_idle and grid != null and local_pos.is_finite() and grid.world_to_cell(local_pos) == LawnGrid.INVALID_CELL:
				off_grid_pressed.emit(local_pos)
		elif mouse.button_index == MOUSE_BUTTON_RIGHT and mouse.pressed and not mouse.canceled:
			right_clicked.emit(_to_local(mouse.position))
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _pointer == NO_POINTER:
		var motion: InputEventMouseMotion = event
		var local_pos: Vector2 = _to_local(motion.position)
		if grid != null and local_pos.is_finite():
			hover_moved.emit(grid.world_to_cell(local_pos), local_pos)


func _input(event: InputEvent) -> void:
	if _pointer == NO_POINTER or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var handled: bool = false
	if event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index >= 0:
			handled = move_pointer(drag.index, _to_local(drag.position))
	elif event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.index >= 0 and (touch.canceled or not touch.pressed):
			handled = end_pointer(touch.index, _to_local(touch.position), touch.canceled)
	elif event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		handled = move_pointer(MOUSE_POINTER, _to_local(motion.position))
	elif event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event
		if mouse.button_index == MOUSE_BUTTON_LEFT and (mouse.canceled or not mouse.pressed):
			handled = end_pointer(MOUSE_POINTER, _to_local(mouse.position), mouse.canceled)
	if handled:
		get_viewport().set_input_as_handled()


## These methods also allow seed-packet UI to hand a drag to the board explicitly.
func begin_pointer(pointer_id: int, local_position: Vector2) -> bool:
	if grid == null or pointer_id < MOUSE_POINTER or _pointer != NO_POINTER:
		return false
	var cell: Vector2i = grid.world_to_cell(local_position)
	if cell == LawnGrid.INVALID_CELL:
		return false
	_pointer = pointer_id
	_last_position = local_position
	pointer_started.emit(cell, local_position)
	return true


func move_pointer(pointer_id: int, local_position: Vector2) -> bool:
	if _pointer == NO_POINTER or pointer_id != _pointer or not local_position.is_finite():
		return false
	_last_position = local_position
	var cell: Vector2i = LawnGrid.INVALID_CELL
	if grid != null:
		cell = grid.world_to_cell(local_position)
	pointer_moved.emit(cell, local_position)
	return true


func end_pointer(pointer_id: int, local_position: Vector2, cancelled: bool = false) -> bool:
	if _pointer == NO_POINTER or pointer_id != _pointer:
		return false
	_pointer = NO_POINTER
	if not local_position.is_finite():
		pointer_released.emit(LawnGrid.INVALID_CELL, _last_position, true)
		return true
	var cell: Vector2i = LawnGrid.INVALID_CELL
	if grid != null:
		cell = grid.world_to_cell(local_position)
	pointer_released.emit(cell, local_position, cancelled or cell == LawnGrid.INVALID_CELL)
	return true


func cancel_pointer() -> void:
	if _pointer != NO_POINTER:
		end_pointer(_pointer, _last_position, true)


func has_active_pointer() -> bool:
	return _pointer != NO_POINTER


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_EXIT_TREE, NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			cancel_pointer()


func _to_local(viewport_position: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * viewport_position


## Public coordinate helper for converting HUD viewport positions (e.g. seed drags) to board local space.
func viewport_to_local(viewport_position: Vector2) -> Vector2:
	return _to_local(viewport_position)
