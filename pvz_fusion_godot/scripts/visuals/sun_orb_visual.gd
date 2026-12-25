class_name SunOrbVisual
extends Node2D

## Glowing rotating PvZ2-style collectible sun orb with juicy collection tween.

var _amount: int = 25
var _base_scale: float = 1.0
var _time: float = 0.0
var _is_collecting: bool = false
var _collect_tween: Tween = null


func set_amount(amount: int) -> void:
	_amount = maxi(amount, 5)
	if _amount <= 10:
		_base_scale = 0.64
	elif _amount <= 15:
		_base_scale = 0.84
	elif _amount <= 25:
		_base_scale = 1.0
	else:
		_base_scale = 1.24
	if not _is_collecting:
		scale = Vector2(_base_scale, _base_scale)
	queue_redraw()


func play_collect_tween(target_pos: Vector2) -> void:
	_is_collecting = true
	z_index = 60
	if _collect_tween != null and _collect_tween.is_valid():
		_collect_tween.kill()
	if not is_inside_tree():
		position = target_pos
		return
	var start_pos: Vector2 = global_position
	var pop_pos: Vector2 = start_pos + Vector2(0.0, -34.0)
	_collect_tween = create_tween()
	_collect_tween.tween_property(self, "global_position", pop_pos, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_collect_tween.parallel().tween_property(self, "scale", Vector2(_base_scale * 1.28, _base_scale * 1.28), 0.09)
	_collect_tween.tween_property(self, "global_position", target_pos, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_collect_tween.parallel().tween_property(self, "scale", Vector2(_base_scale * 0.42, _base_scale * 0.42), 0.34)
	_collect_tween.parallel().tween_property(self, "modulate:a", 0.35, 0.34)


func _process(delta: float) -> void:
	_time += delta
	if not _is_collecting:
		var pulse: float = 1.0 + sin(_time * 4.5) * 0.055
		scale = Vector2(_base_scale * pulse, _base_scale * pulse)
	queue_redraw()


func _draw() -> void:
	var outer_glow_r: float = 48.0 + sin(_time * 4.5) * 3.5
	draw_circle(Vector2.ZERO, outer_glow_r, Color(1.0, 0.84, 0.16, 0.22))
	draw_circle(Vector2.ZERO, outer_glow_r * 0.76, Color(1.0, 0.90, 0.24, 0.34))

	# Outer 12-point warm amber sunbeams rotating clockwise.
	_draw_sun_star(12, 38.0, 26.0, _time * 0.65, Color(1.0, 0.68, 0.06, 0.95), Color(0.56, 0.30, 0.02, 0.90))
	# Inner 8-point bright lemon rays counter-rotating.
	_draw_sun_star(8, 32.0, 22.0, -_time * 0.90, Color(1.0, 0.90, 0.20, 0.98), Color(0.0, 0.0, 0.0, 0.0))

	# Plump sunlit glowing center orb.
	draw_circle(Vector2.ZERO, 22.0, Color(1.0, 0.80, 0.12, 1.0))
	draw_circle(Vector2.ZERO, 17.5, Color(1.0, 0.96, 0.56, 1.0))
	draw_circle(Vector2(-6.0, -6.5), 7.2, Color(1.0, 1.0, 0.94, 0.92))
	draw_circle(Vector2(6.5, 6.5), 3.4, Color(1.0, 0.82, 0.20, 0.65))


func _draw_sun_star(points_count: int, outer_r: float, inner_r: float, rot: float, fill_col: Color, outline_col: Color) -> void:
	var total: int = points_count * 2
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(total)
	for i: int in range(total):
		var ang: float = rot + TAU * float(i) / float(total)
		var r: float = outer_r if (i % 2 == 0) else inner_r
		pts[i] = Vector2(cos(ang) * r, sin(ang) * r)
	if outline_col.a > 0.01:
		var out_pts: PackedVector2Array = PackedVector2Array()
		out_pts.resize(total)
		for i: int in range(total):
			out_pts[i] = pts[i] * 1.06
		draw_colored_polygon(out_pts, outline_col)
	draw_colored_polygon(pts, fill_col)
