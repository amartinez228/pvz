class_name LawnMowerVisual
extends Node2D

## Chunky PvZ2-styled red lawnmower with spinning wheels, engine vibration,
## and active exhaust puffs when clearing a lane.

var _is_active: bool = false
var _time: float = 0.0
var _wheel_angle: float = 0.0


func set_active(active: bool) -> void:
	_is_active = active
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if _is_active:
		_wheel_angle += delta * 26.0
		queue_redraw()


func _draw() -> void:
	var rumble_y: float = sin(_time * 58.0) * 2.2 if _is_active else 0.0
	var rumble_rot: float = sin(_time * 42.0) * 0.025 if _is_active else 0.0

	# Ground drop shadow.
	draw_set_transform(Vector2(0.0, 32.0), 0.0, Vector2(1.0, 0.34))
	draw_circle(Vector2.ZERO, 44.0, Color(0.05, 0.14, 0.04, 0.38))
	draw_set_transform(Vector2(0.0, rumble_y), rumble_rot, Vector2.ONE)

	# Exhaust smoke puffs trailing left when active!
	if _is_active:
		for i: int in range(3):
			var phase: float = fmod(_time * 4.5 + float(i) * 0.33, 1.0)
			var puff_pos: Vector2 = Vector2(-38.0 - phase * 48.0, -14.0 - phase * 22.0)
			var puff_r: float = lerpf(8.0, 22.0, phase)
			var puff_a: float = clampf((1.0 - phase) * 0.65, 0.0, 0.65)
			draw_circle(puff_pos, puff_r, Color(0.92, 0.94, 0.96, puff_a))

	var outline: Color = Color(0.14, 0.10, 0.10, 1.0)

	# Angled mower handlebar (back-left).
	draw_line(Vector2(-24.0, -4.0), Vector2(-50.0, -46.0), outline, 9.0, true)
	draw_line(Vector2(-24.0, -4.0), Vector2(-50.0, -46.0), Color(0.74, 0.78, 0.82), 5.0, true)
	draw_line(Vector2(-56.0, -44.0), Vector2(-42.0, -50.0), outline, 11.0, true)
	draw_line(Vector2(-56.0, -44.0), Vector2(-42.0, -50.0), Color(0.90, 0.16, 0.16), 6.5, true)

	# Chrome engine block sitting on mower deck.
	_draw_outlined_rect(Rect2(-22.0, -28.0, 34.0, 22.0), Color(0.72, 0.77, 0.82), outline, 3.0)
	draw_rect(Rect2(-18.0, -24.0, 10.0, 14.0), Color(0.92, 0.96, 1.0, 0.75), true)
	# Engine cooling fins.
	for fin: int in range(3):
		var fy: float = -22.0 + float(fin) * 5.0
		draw_line(Vector2(-4.0, fy), Vector2(8.0, fy), Color(0.32, 0.36, 0.42), 2.4, true)
	# Red pull-cord cap on top.
	_draw_outlined_rect(Rect2(-16.0, -35.0, 22.0, 8.0), Color(0.92, 0.18, 0.18), outline, 2.5)

	# Chunky cherry-red PvZ2 mower body deck.
	var body_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-38.0, 16.0), Vector2(-34.0, -6.0), Vector2(18.0, -12.0),
		Vector2(44.0, 2.0), Vector2(46.0, 18.0), Vector2(-36.0, 20.0),
	])
	var body_outline: PackedVector2Array = PackedVector2Array()
	body_outline.resize(body_pts.size())
	for i: int in range(body_pts.size()):
		body_outline[i] = body_pts[i] * 1.06
	draw_colored_polygon(body_outline, outline)
	draw_colored_polygon(body_pts, Color(0.88, 0.16, 0.18, 1.0))

	# Crisp white-and-gold racing stripe across side of deck.
	draw_colored_polygon(PackedVector2Array([
		Vector2(-30.0, 2.0), Vector2(36.0, 2.0), Vector2(40.0, 9.0), Vector2(-32.0, 9.0),
	]), Color(1.0, 0.96, 0.82, 0.92))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-24.0, -4.0), Vector2(22.0, -6.0), Vector2(24.0, -2.0), Vector2(-24.0, -1.0),
	]), Color(1.0, 0.56, 0.52, 0.65))

	# Spinning rubber wheels + chrome hubcaps!
	_draw_wheel(Vector2(-22.0, 20.0), 15.0)
	_draw_wheel(Vector2(24.0, 21.0), 13.5)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_wheel(center: Vector2, radius: float) -> void:
	draw_circle(center, radius + 2.5, Color(0.10, 0.10, 0.12))
	draw_circle(center, radius, Color(0.22, 0.24, 0.27))
	draw_circle(center, radius * 0.54, Color(0.84, 0.88, 0.92))
	# Rotating spoke lines to sell motion.
	for i: int in range(3):
		var ang: float = _wheel_angle + float(i) * (TAU / 3.0)
		var p1: Vector2 = center + Vector2(cos(ang), sin(ang)) * (radius * 0.50)
		var p2: Vector2 = center - Vector2(cos(ang), sin(ang)) * (radius * 0.50)
		draw_line(p1, p2, Color(0.32, 0.36, 0.42), 2.2, true)
	draw_circle(center, 3.0, Color(0.88, 0.18, 0.18))


func _draw_outlined_rect(rect: Rect2, fill: Color, outline: Color, border: float) -> void:
	draw_rect(rect.grow(border), outline, true)
	draw_rect(rect, fill, true)
