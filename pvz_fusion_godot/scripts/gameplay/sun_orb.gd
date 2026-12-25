class_name SunOrb
extends Node2D

## Collectible PvZ2 sun orb (sky drop or plant/fusion arc) with generous mobile touch/swipe
## hitbox (>= 72px) and snappy 0.42s quadratic Bezier flight straight into the top-left Sun Counter.

signal arrived_at_hud(orb: SunOrb, amount: int, target_pos: Vector2)

const COLLECT_RADIUS_PX: float = 84.0
const LIFETIME_SEC: float = 14.0
const SKY_FALL_SPEED_PX: float = 95.0
const ARC_DURATION_SEC: float = 0.55
const COLLECT_DURATION_SEC: float = 0.42

var amount: int = 25
var is_collected: bool = false
var is_expired: bool = false
var visual: SunOrbVisual = null

var _from_sky: bool = false
var _start_pos: Vector2 = Vector2.ZERO
var _target_pos: Vector2 = Vector2.ZERO
var _elapsed: float = 0.0
var _landed_elapsed: float = 0.0
var _has_landed: bool = false
var _collect_anim_elapsed: float = 0.0
var _bezier_p0: Vector2 = Vector2.ZERO
var _bezier_p1: Vector2 = Vector2.ZERO
var _bezier_p2: Vector2 = Vector2.ZERO


func setup(p_amount: int, p_start_pos: Vector2, p_target_pos: Vector2, p_from_sky: bool) -> void:
	amount = maxi(1, p_amount)
	_from_sky = p_from_sky
	_start_pos = p_start_pos
	_target_pos = p_target_pos
	_elapsed = 0.0
	_landed_elapsed = 0.0
	_has_landed = false
	is_collected = false
	is_expired = false
	position = p_start_pos
	scale = Vector2.ONE
	modulate = Color.WHITE
	z_index = 200
	name = "SunOrb_%d" % amount

	visual = SunOrbVisual.new()
	visual.name = "Visual"
	add_child(visual)
	visual.set_amount(amount)


func tick_orb(delta: float) -> void:
	if is_expired:
		return
	if is_collected:
		_collect_anim_elapsed += delta
		var t: float = clampf(_collect_anim_elapsed / COLLECT_DURATION_SEC, 0.0, 1.0)
		# Snappy cubic ease-in-out curve along quadratic Bezier arc into the Sun Counter medallion.
		var ease_t: float = t * t * (3.0 - 2.0 * t)
		var u: float = 1.0 - ease_t
		position = u * u * _bezier_p0 + 2.0 * u * ease_t * _bezier_p1 + ease_t * ease_t * _bezier_p2
		var sc: float = lerpf(1.16, 0.34, ease_t) if t > 0.14 else lerpf(1.0, 1.16, t / 0.14)
		scale = Vector2(sc, sc)
		if t > 0.72:
			modulate.a = lerpf(1.0, 0.25, (t - 0.72) / 0.28)
		if t >= 1.0:
			is_expired = true
			arrived_at_hud.emit(self, amount, _bezier_p2)
			queue_free()
		return

	_elapsed += delta
	if not _has_landed:
		if _from_sky:
			position.y = minf(_target_pos.y, position.y + SKY_FALL_SPEED_PX * delta)
			position.x = _start_pos.x + sin(_elapsed * 2.2) * 14.0
			if position.y >= _target_pos.y - 0.5:
				_has_landed = true
		else:
			var t: float = clampf(_elapsed / ARC_DURATION_SEC, 0.0, 1.0)
			var base_pos: Vector2 = _start_pos.lerp(_target_pos, t)
			var arc_height: float = 72.0 * 4.0 * t * (1.0 - t)
			position = base_pos + Vector2(0.0, -arc_height)
			if t >= 1.0:
				position = _target_pos
				_has_landed = true
	else:
		_landed_elapsed += delta
		if _landed_elapsed >= LIFETIME_SEC - 3.0:
			var blink: float = 0.55 + 0.45 * sin(_landed_elapsed * 14.0)
			modulate.a = blink
		if _landed_elapsed >= LIFETIME_SEC:
			is_expired = true
			queue_free()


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
	_bezier_p1 = mid + Vector2(-42.0, -148.0)
	modulate.a = 1.0
	z_index = 260


func get_collect_target_world_pos() -> Vector2:
	return _bezier_p2
