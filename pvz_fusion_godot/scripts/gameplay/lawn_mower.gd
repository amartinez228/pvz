class_name LawnMower
extends Node2D

## Per-lane defensive lawnmower sitting at MOWER_X_CELL (-0.65).
## Triggers once when a zombie breaches its lane, mows down every zombie in that lane,
## then becomes SPENT (leaving the lane vulnerable to a second breach -> level_failed).

enum State { IDLE, ACTIVE, SPENT }

const MOWER_SPEED_CELLS_PER_SEC: float = 6.8
const MOWER_EXIT_X_CELL: float = 10.6

var lane: int = 0
var x_cell: float = -0.65
var state: int = State.IDLE
var visual: LawnMowerVisual = null


func setup(p_lane: int, p_start_x_cell: float, p_world_pos: Vector2) -> void:
	lane = p_lane
	x_cell = p_start_x_cell
	state = State.IDLE
	position = p_world_pos
	visible = true
	name = "LawnMower_%d" % p_lane

	visual = LawnMowerVisual.new()
	visual.name = "Visual"
	add_child(visual)
	visual.set_active(false)


func trigger() -> bool:
	if state != State.IDLE:
		return false
	state = State.ACTIVE
	if visual != null:
		visual.set_active(true)
	return true


func is_idle() -> bool:
	return state == State.IDLE


func is_active() -> bool:
	return state == State.ACTIVE


func is_spent() -> bool:
	return state == State.SPENT


func advance_mower(delta: float, grid: LawnGrid) -> void:
	if state != State.ACTIVE:
		return
	x_cell += MOWER_SPEED_CELLS_PER_SEC * delta
	if grid != null:
		position = grid.continuous_cell_to_world(Vector2(x_cell, float(lane)))
	if x_cell >= MOWER_EXIT_X_CELL:
		state = State.SPENT
		visible = false
		if visual != null:
			visual.set_active(false)
