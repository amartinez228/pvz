extends SceneTree

## Synthetic, standalone headless checks; no game data, scenes, or registry access.
## Run: godot --headless --disable-crash-handler --log-file <temporary-path>
##      --path pvz_fusion_godot --script res://tests/validate_lawn_grid.gd

const Grid: GDScript = preload("res://scripts/gameplay/lawn_grid.gd")

var _failures: Array[String] = []
var _checks: int = 0


func _initialize() -> void:
	_test_defaults()
	_test_geometry()
	_test_occupancy()
	_test_configuration()
	if _failures.is_empty():
		print("[PASS] LawnGrid: %d synthetic checks." % _checks)
		quit(0)
	else:
		for failure: String in _failures:
			push_error(failure)
		print("[FAIL] LawnGrid: %d of %d checks failed." % [_failures.size(), _checks])
		quit(1)


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _expect_empty(grid: Grid, label: String) -> void:
	for row: int in range(grid.rows):
		for column: int in range(grid.columns):
			_expect(grid.get_occupant(Vector2i(column, row)) == null, label)


func _test_defaults() -> void:
	var grid: Grid = Grid.new()
	_expect(grid is RefCounted, "LawnGrid must be RefCounted.")
	_expect(grid.rows == 5 and grid.columns == 9, "Default dimensions must be 5 rows by 9 columns.")
	_expect(grid.bounds == Rect2(0.0, 0.0, 9.0, 5.0), "Default bounds must use unit cells.")
	_expect(grid.cell_size == Vector2.ONE, "Default cell size must be one world unit.")
	_expect_empty(grid, "Default occupancy must be empty.")
	_expect(grid.is_inside(Vector2i.ZERO), "First cell must be inside.")
	_expect(grid.is_inside(Vector2i(8, 4)), "Last default cell must be inside.")
	_expect(grid.world_to_cell(Vector2.ZERO) == Vector2i.ZERO, "Top-left world corner must be included.")
	_expect(grid.cell_to_world(Vector2i(8, 4)) == Vector2(8.5, 4.5), "cell_to_world must return centers.")
	for cell: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(9, 0), Vector2i(0, 5)]:
		_expect(not grid.is_inside(cell), "Out-of-bounds cell must be outside: %s" % cell)
		_expect(grid.cell_to_world(cell) == Vector2.INF, "Invalid cell must return Vector2.INF.")
	for point: Vector2 in [Vector2(-0.01, 0.5), Vector2(0.5, -0.01), Vector2(9.0, 0.5), Vector2(0.5, 5.0), Vector2(9.0, 5.0), Vector2(INF, 0.0), Vector2(0.0, -INF), Vector2(NAN, 0.0), Vector2(0.0, NAN)]:
		_expect(grid.world_to_cell(point) == Vector2i(-1, -1), "Outside/non-finite point must return invalid cell: %s" % point)


func _test_geometry() -> void:
	var grid: Grid = Grid.new()
	var rect: Rect2 = Rect2(-12.5, 7.25, 30.0, 12.0)
	_expect(grid.configure(rect, 3, 4), "Valid offset non-square rectangle must configure.")
	_expect(grid.cell_size == Vector2(7.5, 4.0), "Cell size must follow the rectangle and subdivision.")
	_expect(grid.world_to_cell(rect.position) == Vector2i.ZERO, "Offset top-left corner must be included.")
	_expect(grid.cell_to_world(Vector2i.ZERO) == Vector2(-8.75, 9.25), "Offset first cell center must be correct.")
	_expect(grid.cell_to_world(Vector2i(3, 2)) == Vector2(13.75, 17.25), "Offset last cell center must be correct.")
	_expect(grid.world_to_cell(Vector2(-5.0, 11.25)) == Vector2i(1, 1), "Internal boundaries belong to the next column/row.")
	_expect(grid.world_to_cell(rect.end - Vector2(0.001, 0.001)) == Vector2i(3, 2), "Point just inside the far corner belongs to the last cell.")
	_expect(grid.world_to_cell(rect.position - Vector2(0.001, 0.0)) == Grid.INVALID_CELL, "Point just left must not truncate into column zero.")
	_expect(grid.world_to_cell(rect.position - Vector2(0.0, 0.001)) == Grid.INVALID_CELL, "Point just above must not truncate into row zero.")
	_expect(grid.world_to_cell(Vector2(rect.end.x, rect.position.y)) == Grid.INVALID_CELL, "Offset right edge must be excluded.")
	_expect(grid.world_to_cell(Vector2(rect.position.x, rect.end.y)) == Grid.INVALID_CELL, "Offset bottom edge must be excluded.")

	# Include fractional dimensions and the handoff's numeric layout as caller-supplied geometry.
	for sample: Rect2 in [rect, Rect2(0.1, -0.2, 2.7, 1.9), Rect2(360.0, 175.0, 1278.0, 875.0)]:
		_expect(grid.configure(sample), "Sample geometry must configure with default 5x9 dimensions.")
		for row: int in range(grid.rows):
			for column: int in range(grid.columns):
				var cell: Vector2i = Vector2i(column, row)
				var center: Vector2 = grid.cell_to_world(cell)
				_expect(sample.has_point(center), "Each center must lie inside its rectangle.")
				_expect(grid.world_to_cell(center) == cell, "Every cell center must round-trip: %s" % cell)


func _test_occupancy() -> void:
	var grid: Grid = Grid.new()
	var other: Grid = Grid.new()
	var first: Vector2i = Vector2i(2, 1)
	var second: Vector2i = Vector2i(8, 4)
	var placeholder: RefCounted = RefCounted.new()
	_expect(grid.occupy(first, placeholder), "Empty cell must accept a synthetic occupant.")
	_expect(is_same(grid.get_occupant(first), placeholder), "Getter must preserve occupant identity.")
	_expect(not grid.occupy(first, "replacement"), "Occupied cell must reject replacement.")
	_expect(is_same(grid.get_occupant(first), placeholder), "Rejected replacement must preserve occupant.")
	_expect(grid.occupy(second, "placeholder"), "Separate cells must be independent.")
	_expect(other.get_occupant(first) == null, "Grid instances must not share occupancy.")
	_expect(not grid.occupy(Vector2i.ZERO, null), "Null must not be accepted as an occupant.")
	_expect(grid.occupy(Vector2i.ZERO, false), "False must be accepted as a non-null occupant.")
	_expect(not grid.occupy(Vector2i.ZERO, true), "False occupant must still reserve its cell.")
	_expect(is_same(grid.remove(Vector2i.ZERO), false), "Remove must return a false occupant unchanged.")
	_expect(grid.occupy(Vector2i.ZERO, 0), "Zero must be accepted as an occupant.")
	_expect(is_same(grid.get_occupant(Vector2i.ZERO), 0), "Getter must preserve zero.")
	_expect(not grid.occupy(Vector2i.ZERO, 1), "Zero occupant must still reserve its cell.")
	for cell: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(9, 0), Vector2i(0, 5), Vector2i(9999, 9999)]:
		_expect(grid.get_occupant(cell) == null, "Out-of-bounds getter must return null.")
		_expect(not grid.occupy(cell, placeholder), "Out-of-bounds occupation must fail.")
		_expect(grid.remove(cell) == null, "Out-of-bounds removal must return null.")
	_expect(is_same(grid.get_occupant(first), placeholder), "Invalid operations must preserve valid occupants.")
	_expect(is_same(grid.remove(first), placeholder), "Remove must return the original occupant.")
	_expect(grid.get_occupant(first) == null, "Remove must release the cell.")
	_expect(grid.remove(first) == null, "Removing an empty cell must return null.")
	_expect(grid.occupy(first, "new placeholder"), "Removed cell must be reusable.")
	grid.clear()
	_expect_empty(grid, "Clear must release every cell.")
	grid.clear()
	_expect(grid.occupy(first, placeholder), "Repeated clear must leave cells reusable.")


func _test_configuration() -> void:
	var grid: Grid = Grid.new()
	var rect: Rect2 = Rect2(20.0, -10.0, 40.0, 30.0)
	var cell: Vector2i = Vector2i(1, 1)
	_expect(grid.configure(rect, 3, 4), "Initial custom configuration must succeed.")
	_expect(grid.occupy(cell, "preserved"), "Configuration test must seed an occupant.")
	for invalid_size: Vector2i in [Vector2i(0, 4), Vector2i(-1, 4), Vector2i(3, 0), Vector2i(3, -1)]:
		_expect(not grid.configure(Rect2(0.0, 0.0, 2.0, 2.0), invalid_size.x, invalid_size.y), "Configure must reject nonpositive row/column counts.")
		_expect(not grid.resize(invalid_size.x, invalid_size.y), "Resize must reject nonpositive row/column counts.")
		_expect(grid.bounds == rect and grid.rows == 3 and grid.columns == 4, "Invalid dimensions must preserve geometry.")
		_expect(is_same(grid.get_occupant(cell), "preserved"), "Invalid dimensions must preserve occupancy.")
	for invalid_rect: Rect2 in [Rect2(), Rect2(0.0, 0.0, 0.0, 10.0), Rect2(0.0, 0.0, 10.0, 0.0), Rect2(0.0, 0.0, -10.0, 10.0), Rect2(0.0, 0.0, 10.0, -10.0), Rect2(INF, 0.0, 10.0, 10.0), Rect2(0.0, NAN, 10.0, 10.0), Rect2(0.0, 0.0, INF, 10.0), Rect2(0.0, 0.0, 10.0, NAN), Rect2(1.0e30, 0.0, 1.0, 1.0)]:
		_expect(not grid.configure(invalid_rect), "Configure must reject degenerate/non-finite rectangles.")
		_expect(grid.bounds == rect and grid.rows == 3 and grid.columns == 4, "Rejected rectangle must preserve geometry.")
		_expect(is_same(grid.get_occupant(cell), "preserved"), "Rejected rectangle must preserve occupancy.")
	_expect(grid.resize(2, 2), "Valid resize must succeed.")
	_expect(grid.bounds == rect and grid.rows == 2 and grid.columns == 2, "Resize must preserve the rectangle and update dimensions.")
	_expect(grid.cell_size == Vector2(20.0, 15.0), "Resize must update cell size.")
	_expect_empty(grid, "Successful resize must clear occupancy.")
	_expect(grid.occupy(Vector2i(1, 1), "temporary"), "Resized cell must accept an occupant.")
	_expect(grid.configure(rect, 2, 2), "Identical configure must succeed.")
	_expect_empty(grid, "Even identical successful configure must clear occupancy.")
	_expect(grid.occupy(Vector2i.ZERO, "temporary"), "Cell must be reusable after configure.")
	_expect(grid.configure(Rect2(-3.0, -4.0, 6.0, 8.0), 1, 1), "Single-cell configuration must succeed.")
	_expect(grid.get_occupant(Vector2i.ZERO) == null, "New rectangle must clear old occupants.")
	_expect(grid.cell_to_world(Vector2i.ZERO) == Vector2.ZERO, "Single-cell center must be rectangle center.")
	_expect(grid.world_to_cell(Vector2.ZERO) == Vector2i.ZERO, "Single-cell center must round-trip.")
	_expect(grid.configure(rect), "Configure with default dimensions must succeed.")
	_expect(grid.rows == 5 and grid.columns == 9, "Default configure dimensions must reset to 5x9.")
