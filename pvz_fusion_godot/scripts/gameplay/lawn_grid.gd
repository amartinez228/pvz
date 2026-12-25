class_name LawnGrid
extends RefCounted

## Rectangular geometry and one generic occupant per cell; no scene dependencies.
## Cells use (column, row). World positions must use the same space as bounds.
## Change geometry through configure() or resize(); successful changes clear occupants.

const INVALID_CELL: Vector2i = Vector2i(-1, -1)

var bounds: Rect2:
	get:
		return _bounds
var rows: int:
	get:
		return _rows
var columns: int:
	get:
		return _columns
var cell_size: Vector2:
	get:
		return _bounds.size / Vector2(_columns, _rows)

var _bounds: Rect2 = Rect2(0.0, 0.0, 9.0, 5.0)
var _rows: int = 5
var _columns: int = 9
# Godot 4.3 does not support typed dictionaries. Values are non-null Variants.
var _occupants: Dictionary = {}


## Rejects invalid geometry without changing the previous configuration or occupants.
func configure(rect: Rect2, row_count: int = 5, column_count: int = 9) -> bool:
	if row_count <= 0 or column_count <= 0:
		return false
	if not rect.position.is_finite() or not rect.size.is_finite() or not rect.end.is_finite():
		return false
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return false
	if rect.end.x <= rect.position.x or rect.end.y <= rect.position.y:
		return false
	var new_cell_size: Vector2 = rect.size / Vector2(column_count, row_count)
	if new_cell_size.x <= 0.0 or new_cell_size.y <= 0.0:
		return false
	_bounds = rect
	_rows = row_count
	_columns = column_count
	clear()
	return true


## Keeps the world rectangle and changes its subdivision, clearing all occupants.
func resize(row_count: int, column_count: int) -> bool:
	return configure(_bounds, row_count, column_count)


func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < _columns and cell.y >= 0 and cell.y < _rows


## Top/left edges are included; bottom/right edges and non-finite points are outside.
func world_to_cell(world_position: Vector2) -> Vector2i:
	if not world_position.is_finite() or not _bounds.has_point(world_position):
		return INVALID_CELL
	var relative: Vector2 = (world_position - _bounds.position) / _bounds.size
	# A point just inside the far edge can round up during floating-point division.
	return Vector2i(
		mini(floori(relative.x * _columns), _columns - 1),
		mini(floori(relative.y * _rows), _rows - 1)
	)


## Returns the cell center, or Vector2.INF for an out-of-bounds cell.
func cell_to_world(cell: Vector2i) -> Vector2:
	if not is_inside(cell):
		return Vector2.INF
	return _bounds.position + (Vector2(cell) + Vector2(0.5, 0.5)) * cell_size


## Returns null for an empty or out-of-bounds cell (Object.get() is inherited).
func get_occupant(cell: Vector2i) -> Variant:
	if not is_inside(cell):
		return null
	return _occupants.get(cell)


## Fails for out-of-bounds, occupied cells, or null; existing occupants are preserved.
func occupy(cell: Vector2i, occupant: Variant) -> bool:
	if not is_inside(cell) or occupant == null or _occupants.has(cell):
		return false
	_occupants[cell] = occupant
	return true


## Returns the removed occupant, or null if the cell is empty or out of bounds.
func remove(cell: Vector2i) -> Variant:
	if not is_inside(cell):
		return null
	var occupant: Variant = _occupants.get(cell)
	_occupants.erase(cell)
	return occupant


func clear() -> void:
	_occupants.clear()


## Convenience (lane, col) bounds check matching PvZ Fusion coordinate contracts.
func is_in_bounds(lane: int, col: int) -> bool:
	return is_inside(Vector2i(col, lane))


## Convenience (lane, col) center lookup returning Vector2.INF if out of bounds.
func cell_to_world_center(lane: int, col: int) -> Vector2:
	return cell_to_world(Vector2i(col, lane))


## Maps continuous cell-space (x_cell in [0..cols], y_lane in [0..rows-1]) to world space.
## Plant cell (col, lane) sits at x_cell = col + 0.5, y_lane = lane, matching cell_to_world().
func continuous_cell_to_world(cell_pos: Vector2) -> Vector2:
	return Vector2(
		_bounds.position.x + cell_pos.x * cell_size.x,
		_bounds.position.y + (cell_pos.y + 0.5) * cell_size.y
	)


## Inverse of continuous_cell_to_world() for converting world coordinates to cell space.
func world_to_continuous_cell(world_position: Vector2) -> Vector2:
	return Vector2(
		(world_position.x - _bounds.position.x) / cell_size.x,
		(world_position.y - _bounds.position.y) / cell_size.y - 0.5
	)
