class_name ProjectileVisual
extends Node2D

## Vibrant PvZ2-styled procedural visuals for all plant & zombie projectiles.

var _projectile_id: String = "pea"
var _faction: String = "PLANT"
var _spin_angle: float = 0.0
var _pulse_time: float = 0.0


func setup(projectile_id: String, faction: String = "PLANT") -> void:
	_projectile_id = projectile_id
	_faction = faction.to_upper()
	_spin_angle = 0.0
	_pulse_time = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	_pulse_time += delta
	if _projectile_id == "rolling_nut":
		_spin_angle += delta * 10.5
		queue_redraw()
	elif _projectile_id == "super_cherry_bomb" or _projectile_id == "small_sun_pea":
		_spin_angle += delta * 5.2
		queue_redraw()


func _draw() -> void:
	var dir_sign: float = -1.0 if (_faction == "ZOMBIE" or _projectile_id == "zombie_pea") else 1.0

	# Soft ground shadow below projectile for spatial depth.
	draw_set_transform(Vector2(0.0, 26.0), 0.0, Vector2(1.0, 0.42))
	draw_circle(Vector2.ZERO, 14.0, Color(0.05, 0.14, 0.04, 0.24))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	match _projectile_id:
		"pea":
			_draw_standard_pea(dir_sign, Color(0.42, 0.90, 0.20), Color(0.14, 0.34, 0.08), Color(0.84, 1.0, 0.68), 14.0)
		"small_sun_pea":
			_draw_sun_pea(dir_sign)
		"cherry_pea":
			_draw_cherry_pea(dir_sign)
		"rolling_nut":
			_draw_rolling_nut()
		"potato_pea":
			_draw_potato_pea(dir_sign)
		"super_cherry_bomb":
			_draw_super_cherry_bomb(dir_sign)
		"zombie_pea":
			_draw_standard_pea(-1.0, Color(0.68, 0.84, 0.18), Color(0.24, 0.14, 0.28), Color(0.94, 1.0, 0.56), 13.5)
		_:
			_draw_standard_pea(dir_sign, Color(0.45, 0.90, 0.26), Color(0.14, 0.32, 0.08), Color(0.85, 1.0, 0.72), 13.5)


func _draw_standard_pea(dir_sign: float, fill: Color, outline: Color, specular: Color, radius: float) -> void:
	# Motion streak behind projectile.
	draw_circle(Vector2(-dir_sign * radius * 1.15, 0.0), radius * 0.52, Color(fill.r, fill.g, fill.b, 0.26))
	draw_circle(Vector2(-dir_sign * radius * 0.65, 0.0), radius * 0.78, Color(fill.r, fill.g, fill.b, 0.42))
	# Outer crisp rim + core + specular.
	draw_circle(Vector2.ZERO, radius + 2.8, outline)
	draw_circle(Vector2.ZERO, radius, fill)
	draw_circle(Vector2(dir_sign * -3.5, -4.5), radius * 0.36, specular)
	draw_circle(Vector2(dir_sign * 4.5, 4.5), radius * 0.22, Color(outline.r, outline.g, outline.b, 0.22))


func _draw_sun_pea(dir_sign: float) -> void:
	var glow_r: float = 20.0 + sin(_pulse_time * 12.0) * 2.2
	draw_circle(Vector2(-dir_sign * 12.0, 0.0), 10.0, Color(1.0, 0.82, 0.16, 0.32))
	draw_circle(Vector2.ZERO, glow_r, Color(1.0, 0.88, 0.22, 0.36))
	draw_circle(Vector2.ZERO, 16.5, Color(0.44, 0.24, 0.04, 1.0))
	draw_circle(Vector2.ZERO, 14.0, Color(1.0, 0.84, 0.16, 1.0))
	draw_circle(Vector2(-3.0, -4.0), 6.2, Color(1.0, 1.0, 0.80, 0.92))
	# Rotating 4-point solar sparkle.
	for i: int in range(4):
		var ang: float = _spin_angle + float(i) * (PI * 0.5)
		var tip: Vector2 = Vector2(cos(ang), sin(ang)) * 21.0
		draw_line(Vector2.ZERO, tip, Color(1.0, 0.98, 0.68, 0.78), 2.4, true)


func _draw_cherry_pea(dir_sign: float) -> void:
	draw_circle(Vector2(-dir_sign * 14.0, 0.0), 9.0, Color(1.0, 0.25, 0.42, 0.34))
	draw_circle(Vector2.ZERO, 20.0, Color(1.0, 0.20, 0.35, 0.28))
	# Tiny green stem trailing behind.
	draw_line(Vector2(0.0, -10.0), Vector2(-dir_sign * 12.0, -19.0), Color(0.28, 0.78, 0.18), 3.4, true)
	draw_circle(Vector2.ZERO, 17.0, Color(0.32, 0.05, 0.10, 1.0))
	draw_circle(Vector2.ZERO, 14.5, Color(0.94, 0.16, 0.34, 1.0))
	draw_circle(Vector2(-4.0, -5.0), 5.6, Color(1.0, 0.78, 0.84, 0.86))


func _draw_rolling_nut() -> void:
	draw_set_transform(Vector2.ZERO, _spin_angle, Vector2.ONE)
	var pts: PackedVector2Array = PackedVector2Array([
		Vector2(-19.0, -6.0), Vector2(-15.0, -18.0), Vector2(0.0, -22.0),
		Vector2(16.0, -16.0), Vector2(20.0, -2.0), Vector2(15.0, 16.0),
		Vector2(0.0, 21.0), Vector2(-16.0, 15.0),
	])
	var outline_pts: PackedVector2Array = PackedVector2Array()
	outline_pts.resize(pts.size())
	for i: int in range(pts.size()):
		outline_pts[i] = pts[i] * 1.14
	draw_colored_polygon(outline_pts, Color(0.25, 0.14, 0.06, 1.0))
	draw_colored_polygon(pts, Color(0.76, 0.52, 0.27, 1.0))
	draw_circle(Vector2(-6.0, -6.0), 7.0, Color(0.92, 0.76, 0.50, 0.72))
	draw_circle(Vector2(6.0, 6.0), 4.5, Color(0.45, 0.28, 0.12, 0.45))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_potato_pea(dir_sign: float) -> void:
	draw_circle(Vector2(-dir_sign * 13.0, 0.0), 8.5, Color(0.92, 0.68, 0.28, 0.32))
	draw_circle(Vector2.ZERO, 16.5, Color(0.28, 0.16, 0.07, 1.0))
	draw_circle(Vector2.ZERO, 14.0, Color(0.84, 0.60, 0.28, 1.0))
	draw_circle(Vector2(-3.5, -4.5), 5.4, Color(1.0, 0.90, 0.62, 0.85))
	# Red warning dot hinting at explosive origin.
	draw_circle(Vector2(4.0, -4.0), 3.2, Color(1.0, 0.24, 0.16, 0.92))


func _draw_super_cherry_bomb(dir_sign: float) -> void:
	var pulse: float = 0.5 + 0.5 * sin(_pulse_time * 18.0)
	draw_circle(Vector2(-dir_sign * 18.0, 0.0), 14.0, Color(1.0, 0.36, 0.14, 0.36))
	draw_circle(Vector2.ZERO, 28.0 + pulse * 5.0, Color(1.0, 0.28, 0.12, 0.35 + pulse * 0.20))
	draw_line(Vector2(0.0, -14.0), Vector2(-dir_sign * 12.0, -26.0), Color(0.32, 0.80, 0.20), 4.0, true)
	draw_circle(Vector2.ZERO, 23.0, Color(0.28, 0.04, 0.08, 1.0))
	draw_circle(Vector2.ZERO, 20.0, Color(0.88, 0.10, 0.20, 1.0))
	draw_circle(Vector2(-5.0, -6.0), 7.2, Color(1.0, 0.72, 0.62, 0.85))
	# Glowing white-gold spark at stem tip!
	var spark_pos: Vector2 = Vector2(-dir_sign * 12.0, -26.0)
	draw_circle(spark_pos, 6.5 + pulse * 3.0, Color(1.0, 0.86, 0.22, 0.90))
	draw_circle(spark_pos, 3.5, Color(1.0, 1.0, 0.92, 1.0))
