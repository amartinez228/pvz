class_name PlantFoodOrb
extends Node2D

## Glowing emerald PvZ2 Plant Food leaf dropped by glowing Plant Food zombies.
## Supports tap/swipe collection AND automatic collection after 6.5s so players
## never lose Plant Food, arcing smoothly along a quadratic Bezier into the tray.

signal auto_collect_due(orb: PlantFoodOrb)
signal arrived_at_hud(orb: PlantFoodOrb, target_pos: Vector2)

const VISUAL_SCRIPT_PATH: String = "res://scripts/visuals/plant_food_visual.gd"
const COLLECT_RADIUS_PX: float = 88.0
const HOP_DURATION_SEC: float = 0.48
const AUTO_COLLECT_SEC: float = 6.5
const COLLECT_DURATION_SEC: float = 0.45

var is_collected: bool = false
var is_expired: bool = false
var visual: Node2D = null

var _start_pos: Vector2 = Vector2.ZERO
var _target_pos: Vector2 = Vector2.ZERO
var _elapsed: float = 0.0
var _landed_elapsed: float = 0.0
var _has_landed: bool = false
var _auto_requested: bool = false
var _collect_anim_elapsed: float = 0.0
var _bezier_p0: Vector2 = Vector2.ZERO
var _bezier_p1: Vector2 = Vector2.ZERO
var _bezier_p2: Vector2 = Vector2.ZERO
var _use_fallback_draw: bool = false


func setup(p_start_pos: Vector2, p_target_pos: Vector2) -> void:
	_start_pos = p_start_pos
	_target_pos = p_target_pos
	_elapsed = 0.0
	_landed_elapsed = 0.0
	_has_landed = false
	_auto_requested = false
	is_collected = false
	is_expired = false
	position = p_start_pos
	scale = Vector2.ONE
	modulate = Color.WHITE
	z_index = 210
	name = "PlantFoodOrb"

	_use_fallback_draw = true
	if ResourceLoader.exists(VISUAL_SCRIPT_PATH):
		var script_res: Resource = ResourceLoader.load(VISUAL_SCRIPT_PATH)
		if script_res is GDScript:
			var inst: Variant = (script_res as GDScript).new()
			if inst is Node2D:
				visual = inst as Node2D
				visual.name = "Visual"
				add_child(visual)
				if visual.has_method(&"setup"):
					visual.call(&"setup")
				_use_fallback_draw = false
	if _use_fallback_draw:
		queue_redraw()


func tick_orb(delta: float) -> void:
	if is_expired:
		return
	if is_collected:
		_collect_anim_elapsed += delta
		var t: float = clampf(_collect_anim_elapsed / COLLECT_DURATION_SEC, 0.0, 1.0)
		var ease_t: float = t * t * (3.0 - 2.0 * t)
		var u: float = 1.0 - ease_t
		position = u * u * _bezier_p0 + 2.0 * u * ease_t * _bezier_p1 + ease_t * ease_t * _bezier_p2
		var sc: float = lerpf(1.22, 0.38, ease_t) if t > 0.15 else lerpf(1.0, 1.22, t / 0.15)
		scale = Vector2(sc, sc)
		if t > 0.72:
			modulate.a = lerpf(1.0, 0.28, (t - 0.72) / 0.28)
		if t >= 1.0:
			is_expired = true
			arrived_at_hud.emit(self, _bezier_p2)
			queue_free()
		return

	_elapsed += delta
	if not _has_landed:
		var t: float = clampf(_elapsed / HOP_DURATION_SEC, 0.0, 1.0)
		var base_pos: Vector2 = _start_pos.lerp(_target_pos, t)
		var arc_h: float = 84.0 * 4.0 * t * (1.0 - t)
		position = base_pos + Vector2(0.0, -arc_h)
		if t >= 1.0:
			position = _target_pos
			_has_landed = true
	else:
		_landed_elapsed += delta
		var pulse: float = 1.0 + sin(_landed_elapsed * 6.0) * 0.08
		scale = Vector2(pulse, pulse)
		if not _auto_requested and _landed_elapsed >= AUTO_COLLECT_SEC:
			_auto_requested = true
			auto_collect_due.emit(self)


func contains_world_point(world_pos: Vector2) -> bool:
	if is_collected or is_expired or not world_pos.is_finite():
		return false
	return position.distance_to(world_pos) <= COLLECT_RADIUS_PX


func collect(fly_target_world_pos: Vector2) -> void:
	if is_collected or is_expired:
		return
	is_collected = true
	_collect_anim_elapsed = 0.0
	_bezier_p0 = position
	_bezier_p2 = fly_target_world_pos
	var mid: Vector2 = _bezier_p0.lerp(_bezier_p2, 0.45)
	_bezier_p1 = mid + Vector2(-60.0, -140.0)
	modulate.a = 1.0
	z_index = 265


func get_collect_target_world_pos() -> Vector2:
	return _bezier_p2


func _draw() -> void:
	if not _use_fallback_draw:
		return
	draw_circle(Vector2.ZERO, 36.0, Color(0.20, 0.96, 0.36, 0.28))
	draw_circle(Vector2.ZERO, 24.0, Color(0.35, 1.0, 0.45, 0.45))
	var leaf_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-22.0, 6.0),
		Vector2(-10.0, -14.0),
		Vector2(18.0, -18.0),
		Vector2(24.0, -2.0),
		Vector2(8.0, 16.0),
		Vector2(-14.0, 14.0),
	])
	draw_colored_polygon(leaf_pts, Color(0.16, 0.88, 0.28, 1.0))
	draw_line(Vector2(-18.0, 8.0), Vector2(16.0, -12.0), Color(0.76, 1.0, 0.62, 0.95), 3.0)
