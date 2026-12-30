class_name ProjectileVisual
extends Node2D

## Vibrant PvZ2-styled painted Sprite2D visuals for all plant & zombie projectiles,
## with soft radial contact shadows and zero per-frame _draw()/queue_redraw() CPU churn.
## Cleanly falls back to procedural drawing for future custom projectile IDs without PNGs.

const SOFT_SHADOW_TEX_PATH: String = "res://assets/art/props/soft_shadow.png"

var _projectile_id: String = "pea"
var _faction: String = "PLANT"
var _dir_sign: float = 1.0
var _spin_angle: float = 0.0
var _pulse_time: float = 0.0
var _using_painted_sprite: bool = false

var _shadow_sprite: Sprite2D = null
var _trail_root: Node2D = null
var _trail_outer: Polygon2D = null
var _trail_inner: Polygon2D = null
var _main_sprite: Sprite2D = null
var _base_sprite_scale: Vector2 = Vector2.ONE


func setup(projectile_id: String, faction: String = "PLANT", direction_x: float = 0.0) -> void:
	_projectile_id = projectile_id
	_faction = faction.to_upper()
	if absf(direction_x) > 0.001:
		_dir_sign = -1.0 if direction_x < 0.0 else 1.0
	else:
		_dir_sign = -1.0 if (_faction == "ZOMBIE" or _projectile_id.begins_with("zombie_") or _projectile_id == "iron_zombie_pea") else 1.0
	_spin_angle = 0.0
	_pulse_time = 0.0
	_using_painted_sprite = _try_setup_painted_sprite()
	if _using_painted_sprite:
		queue_redraw()
	else:
		if _main_sprite != null:
			_main_sprite.visible = false
		if _shadow_sprite != null:
			_shadow_sprite.visible = false
		if _trail_root != null:
			_trail_root.visible = false
		queue_redraw()


func is_using_painted_sprite() -> bool:
	return _using_painted_sprite


func _process(delta: float) -> void:
	_pulse_time += delta
	if _using_painted_sprite and _main_sprite != null:
		if _projectile_id == "rolling_nut" or _projectile_id == "rolling_cherry_nut":
			_spin_angle += delta * (11.2 if _projectile_id == "rolling_cherry_nut" else 10.5)
			_main_sprite.rotation = _spin_angle
		elif _projectile_id == "super_cherry_bomb":
			_spin_angle += delta * 3.8
			_main_sprite.rotation = sin(_spin_angle) * 0.24
			var pulse_sc: float = 1.0 + sin(_pulse_time * 16.0) * 0.07
			_main_sprite.scale = _base_sprite_scale * pulse_sc
		elif _projectile_id == "small_sun_pea":
			_spin_angle += delta * 4.5
			_main_sprite.rotation = _spin_angle
			var sun_pulse: float = 1.0 + sin(_pulse_time * 12.0) * 0.06
			_main_sprite.scale = _base_sprite_scale * sun_pulse
		elif _projectile_id == "cherry_pea" or _projectile_id == "zombie_cherry_pea" or _projectile_id == "potato_pea":
			_main_sprite.rotation = sin(_pulse_time * 9.0) * 0.12
		if _trail_root != null and _trail_root.visible:
			var shimmer: float = 0.88 + 0.16 * sin(_pulse_time * 24.0)
			_trail_root.scale = Vector2(shimmer, 0.94 + 0.08 * cos(_pulse_time * 18.0))
		return

	if _projectile_id == "rolling_nut" or _projectile_id == "rolling_cherry_nut":
		_spin_angle += delta * 10.5
		queue_redraw()
	elif _projectile_id == "super_cherry_bomb" or _projectile_id == "small_sun_pea":
		_spin_angle += delta * 5.2
		queue_redraw()


func _try_setup_painted_sprite() -> bool:
	var art_id: String = _projectile_id
	if art_id == "zombie_cherry_pea":
		art_id = "cherry_pea"
	elif art_id == "iron_zombie_pea":
		art_id = "zombie_pea"
	elif art_id == "chomper_pea":
		art_id = "pea"
	elif art_id == "super_chomp_bolt":
		art_id = "rolling_nut"
	var png_path: String = "res://assets/art/projectiles/%s.png" % art_id
	if not ResourceLoader.exists(png_path):
		return false
	var loaded: Resource = ResourceLoader.load(png_path)
	if not (loaded is Texture2D):
		return false
	var tex: Texture2D = loaded as Texture2D
	if tex.get_width() <= 0 or tex.get_height() <= 0:
		return false

	if _shadow_sprite == null:
		_shadow_sprite = Sprite2D.new()
		_shadow_sprite.name = "ProjectileShadow"
		_shadow_sprite.position = Vector2(0.0, 26.0)
		if ResourceLoader.exists(SOFT_SHADOW_TEX_PATH):
			var sh_res: Resource = ResourceLoader.load(SOFT_SHADOW_TEX_PATH)
			if sh_res is Texture2D:
				_shadow_sprite.texture = sh_res as Texture2D
		add_child(_shadow_sprite)
	_shadow_sprite.visible = (_shadow_sprite.texture != null)
	var shadow_scale: float = 0.26 if (_projectile_id == "super_cherry_bomb" or _projectile_id == "rolling_cherry_nut") else (0.24 if _projectile_id == "rolling_nut" else 0.19)
	_shadow_sprite.scale = Vector2(shadow_scale, shadow_scale * 0.72)

	if _main_sprite == null:
		_main_sprite = Sprite2D.new()
		_main_sprite.name = "ProjectileSprite"
		_main_sprite.centered = true
		add_child(_main_sprite)

	_ensure_painted_trail()
	var dir_sign: float = _dir_sign
	var trail_col: Color = _get_trail_color(_projectile_id)
	var trail_len: float = 42.0 if _projectile_id == "super_cherry_bomb" else (30.0 if _projectile_id != "rolling_nut" else 22.0)
	var trail_h: float = 15.0 if _projectile_id == "super_cherry_bomb" else 9.5
	_trail_outer.polygon = PackedVector2Array([
		Vector2(0.0, -trail_h),
		Vector2(-dir_sign * trail_len, -trail_h * 0.18),
		Vector2(-dir_sign * trail_len * 1.18, 0.0),
		Vector2(-dir_sign * trail_len, trail_h * 0.18),
		Vector2(0.0, trail_h),
	])
	_trail_outer.color = Color(trail_col.r, trail_col.g, trail_col.b, 0.36)
	_trail_inner.polygon = PackedVector2Array([
		Vector2(0.0, -trail_h * 0.54),
		Vector2(-dir_sign * trail_len * 0.72, 0.0),
		Vector2(0.0, trail_h * 0.54),
	])
	_trail_inner.color = Color(1.0, 0.98, 0.86, 0.44)
	_trail_root.visible = true
	move_child(_trail_root, _main_sprite.get_index())

	var target_px: float = 42.0
	match _projectile_id:
		"super_cherry_bomb":
			target_px = 68.0
		"rolling_cherry_nut":
			target_px = 58.0
		"rolling_nut":
			target_px = 54.0
		"small_sun_pea":
			target_px = 46.0
		"cherry_pea", "zombie_cherry_pea", "potato_pea":
			target_px = 46.0
		"zombie_pea", "iron_zombie_pea":
			target_px = 42.0
		_:
			target_px = 42.0

	var scale_f: float = target_px / float(maxi(tex.get_width(), tex.get_height()))
	_base_sprite_scale = Vector2(scale_f, scale_f)
	_main_sprite.texture = tex
	_main_sprite.scale = _base_sprite_scale
	_main_sprite.rotation = 0.0
	_main_sprite.flip_h = (_dir_sign < 0.0 and _projectile_id != "zombie_pea" and _projectile_id != "iron_zombie_pea")
	_main_sprite.visible = true
	return true


func _ensure_painted_trail() -> void:
	if _trail_root != null:
		return
	_trail_root = Node2D.new()
	_trail_root.name = "CometTrail"
	add_child(_trail_root)
	_trail_outer = Polygon2D.new()
	_trail_outer.name = "OuterStreak"
	_trail_root.add_child(_trail_outer)
	_trail_inner = Polygon2D.new()
	_trail_inner.name = "InnerStreak"
	_trail_root.add_child(_trail_inner)


func _get_trail_color(proj_id: String) -> Color:
	match proj_id:
		"small_sun_pea":
			return Color(1.0, 0.86, 0.16, 1.0)
		"cherry_pea", "zombie_cherry_pea":
			return Color(1.0, 0.24, 0.36, 1.0)
		"super_cherry_bomb":
			return Color(1.0, 0.38, 0.12, 1.0)
		"potato_pea":
			return Color(0.96, 0.72, 0.30, 1.0)
		"rolling_cherry_nut":
			return Color(1.0, 0.30, 0.14, 1.0)
		"rolling_nut":
			return Color(0.86, 0.66, 0.38, 1.0)
		"zombie_pea":
			return Color(0.76, 0.90, 0.20, 1.0)
		_:
			return Color(0.46, 0.96, 0.26, 1.0)


func _draw() -> void:
	if _using_painted_sprite:
		return
	var dir_sign: float = _dir_sign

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
		"rolling_nut", "rolling_cherry_nut":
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
	draw_circle(Vector2(-dir_sign * radius * 1.15, 0.0), radius * 0.52, Color(fill.r, fill.g, fill.b, 0.26))
	draw_circle(Vector2(-dir_sign * radius * 0.65, 0.0), radius * 0.78, Color(fill.r, fill.g, fill.b, 0.42))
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
	for i: int in range(4):
		var ang: float = _spin_angle + float(i) * (PI * 0.5)
		var tip: Vector2 = Vector2(cos(ang), sin(ang)) * 21.0
		draw_line(Vector2.ZERO, tip, Color(1.0, 0.98, 0.68, 0.78), 2.4, true)


func _draw_cherry_pea(dir_sign: float) -> void:
	draw_circle(Vector2(-dir_sign * 14.0, 0.0), 9.0, Color(1.0, 0.25, 0.42, 0.34))
	draw_circle(Vector2.ZERO, 20.0, Color(1.0, 0.20, 0.35, 0.28))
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
	draw_circle(Vector2(4.0, -4.0), 3.2, Color(1.0, 0.24, 0.16, 0.92))


func _draw_super_cherry_bomb(dir_sign: float) -> void:
	var pulse: float = 0.5 + 0.5 * sin(_pulse_time * 18.0)
	draw_circle(Vector2(-dir_sign * 18.0, 0.0), 14.0, Color(1.0, 0.36, 0.14, 0.36))
	draw_circle(Vector2.ZERO, 28.0 + pulse * 5.0, Color(1.0, 0.28, 0.12, 0.35 + pulse * 0.20))
	draw_line(Vector2(0.0, -14.0), Vector2(-dir_sign * 12.0, -26.0), Color(0.32, 0.80, 0.20), 4.0, true)
	draw_circle(Vector2.ZERO, 23.0, Color(0.28, 0.04, 0.08, 1.0))
	draw_circle(Vector2.ZERO, 20.0, Color(0.88, 0.10, 0.20, 1.0))
	draw_circle(Vector2(-5.0, -6.0), 7.2, Color(1.0, 0.72, 0.62, 0.85))
	var spark_pos: Vector2 = Vector2(-dir_sign * 12.0, -26.0)
	draw_circle(spark_pos, 6.5 + pulse * 3.0, Color(1.0, 0.86, 0.22, 0.90))
	draw_circle(spark_pos, 3.5, Color(1.0, 1.0, 0.92, 1.0))
