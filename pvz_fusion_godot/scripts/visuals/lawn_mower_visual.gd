class_name LawnMowerVisual
extends Node2D

## Studio-painted PvZ2 red lawnmower using lawn_mower.png with grounded shadow,
## active engine vibration rumble, and animated exhaust smoke puffs when triggered.

const LAWN_MOWER_TEX_PATH: String = "res://assets/art/ui/lawn_mower.png"

var _is_active: bool = false
var _time: float = 0.0
var _wheel_angle: float = 0.0
var _sprite: Sprite2D = null
var _use_sprite: bool = false


func _ready() -> void:
	_try_load_sprite()
	queue_redraw()


func set_active(active: bool) -> void:
	_is_active = active
	if _sprite != null and not active:
		_sprite.position = Vector2(0.0, -6.0)
		_sprite.rotation = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if _is_active:
		_wheel_angle += delta * 26.0
		if _sprite != null:
			_sprite.position = Vector2(sin(_time * 44.0) * 1.8, -6.0 + sin(_time * 62.0) * 2.4)
			_sprite.rotation = sin(_time * 40.0) * 0.032
		queue_redraw()


func _draw() -> void:
	# Soft ground drop shadow.
	draw_set_transform(Vector2(2.0, 32.0), 0.0, Vector2(1.0, 0.34))
	draw_circle(Vector2.ZERO, 48.0, Color(0.05, 0.14, 0.04, 0.36))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Exhaust smoke puffs trailing left when mowing down a lane!
	if _is_active:
		for i: int in range(3):
			var phase: float = fmod(_time * 4.5 + float(i) * 0.33, 1.0)
			var puff_pos: Vector2 = Vector2(-42.0 - phase * 52.0, -12.0 - phase * 24.0)
			var puff_r: float = lerpf(8.0, 24.0, phase)
			var puff_a: float = clampf((1.0 - phase) * 0.65, 0.0, 0.65)
			draw_circle(puff_pos, puff_r, Color(0.92, 0.94, 0.96, puff_a))

	if _use_sprite:
		return

	# Clean procedural fallback when lawn_mower.png is absent.
	var rumble_y: float = sin(_time * 58.0) * 2.2 if _is_active else 0.0
	var rumble_rot: float = sin(_time * 42.0) * 0.025 if _is_active else 0.0
	draw_set_transform(Vector2(0.0, rumble_y), rumble_rot, Vector2.ONE)
	var outline: Color = Color(0.14, 0.10, 0.10, 1.0)
	draw_line(Vector2(-24.0, -4.0), Vector2(-50.0, -46.0), outline, 9.0, true)
	draw_line(Vector2(-24.0, -4.0), Vector2(-50.0, -46.0), Color(0.74, 0.78, 0.82), 5.0, true)
	draw_rect(Rect2(-25.0, -31.0, 40.0, 28.0), outline, true)
	draw_rect(Rect2(-22.0, -28.0, 34.0, 22.0), Color(0.72, 0.77, 0.82), true)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-38.0, 16.0), Vector2(-34.0, -6.0), Vector2(18.0, -12.0),
		Vector2(44.0, 2.0), Vector2(46.0, 18.0), Vector2(-36.0, 20.0),
	]), Color(0.88, 0.16, 0.18, 1.0))
	draw_circle(Vector2(-22.0, 20.0), 15.0, Color(0.22, 0.24, 0.27))
	draw_circle(Vector2(24.0, 21.0), 13.5, Color(0.22, 0.24, 0.27))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _try_load_sprite() -> void:
	if _sprite != null or not ResourceLoader.exists(LAWN_MOWER_TEX_PATH):
		return
	var loaded: Resource = ResourceLoader.load(LAWN_MOWER_TEX_PATH)
	if loaded is Texture2D:
		var tex: Texture2D = loaded as Texture2D
		if tex.get_width() > 0 and tex.get_height() > 0:
			_sprite = Sprite2D.new()
			_sprite.name = "LawnMowerSprite"
			_sprite.texture = tex
			_sprite.position = Vector2(0.0, -6.0)
			var s: float = 114.0 / float(maxi(tex.get_width(), tex.get_height()))
			_sprite.scale = Vector2(s, s)
			add_child(_sprite)
			_use_sprite = true
