class_name PlantFoodVisual
extends Node2D

## Glowing emerald PvZ2 Plant Food leaf collectible using painted plant_food_leaf.png
## with pulsing neon aura, orbiting sparkles, and smooth curved collection arc.

const PLANT_FOOD_TEX_PATH: String = "res://assets/art/ui/plant_food_leaf.png"

var _time: float = 0.0
var _is_collecting: bool = false
var _collect_tween: Tween = null
var _sprite: Sprite2D = null
var _use_sprite: bool = false


func _ready() -> void:
	setup()


func setup() -> void:
	_try_load_sprite()
	_is_collecting = false
	scale = Vector2.ONE
	modulate = Color.WHITE
	queue_redraw()


func play_collect_arc(target_pos: Vector2) -> void:
	play_collect_tween(target_pos)


func play_collect_tween(target_pos: Vector2) -> void:
	_is_collecting = true
	z_index = 62
	if _collect_tween != null and _collect_tween.is_valid():
		_collect_tween.kill()
	if not is_inside_tree():
		position = target_pos
		return
	var start_pos: Vector2 = global_position
	var pop_pos: Vector2 = start_pos + Vector2(0.0, -42.0)
	_collect_tween = create_tween()
	_collect_tween.tween_property(self, "global_position", pop_pos, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_collect_tween.parallel().tween_property(self, "scale", Vector2(1.32, 1.32), 0.10)
	_collect_tween.tween_property(self, "global_position", target_pos, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_collect_tween.parallel().tween_property(self, "scale", Vector2(0.45, 0.45), 0.36)
	_collect_tween.parallel().tween_property(self, "modulate:a", 0.35, 0.36)


func _process(delta: float) -> void:
	_time += delta
	if not _is_collecting:
		var pulse: float = 1.0 + sin(_time * 5.2) * 0.065
		scale = Vector2(pulse, pulse)
		rotation = sin(_time * 3.1) * 0.10
	queue_redraw()


func _draw() -> void:
	var pulse: float = 0.5 + 0.5 * sin(_time * 6.0)
	draw_circle(Vector2.ZERO, 44.0 + pulse * 6.0, Color(0.16, 1.0, 0.38, 0.24 + pulse * 0.10))
	draw_circle(Vector2.ZERO, 31.0 + pulse * 4.0, Color(0.48, 1.0, 0.58, 0.38 + pulse * 0.12))

	for i: int in range(4):
		var ang: float = _time * 1.4 + float(i) * (PI * 0.5)
		var sp: Vector2 = Vector2(cos(ang), sin(ang)) * (32.0 + pulse * 4.0)
		draw_circle(sp, 4.0, Color(0.90, 1.0, 0.72, 0.90))

	if _use_sprite:
		return

	var leaf_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-24.0, 16.0), Vector2(-26.0, -4.0), Vector2(-10.0, -24.0),
		Vector2(24.0, -24.0), Vector2(22.0, 6.0), Vector2(4.0, 22.0), Vector2(-14.0, 20.0),
	])
	var outline_pts: PackedVector2Array = PackedVector2Array()
	outline_pts.resize(leaf_pts.size())
	for i: int in range(leaf_pts.size()):
		outline_pts[i] = leaf_pts[i] * 1.12
	draw_colored_polygon(outline_pts, Color(0.05, 0.28, 0.10, 1.0))
	draw_colored_polygon(leaf_pts, Color(0.22, 0.94, 0.34, 1.0))
	draw_line(Vector2(-26.0, 20.0), Vector2(18.0, -18.0), Color(0.88, 1.0, 0.74, 0.96), 4.0, true)


func _try_load_sprite() -> void:
	if _sprite != null or not ResourceLoader.exists(PLANT_FOOD_TEX_PATH):
		return
	var res: Resource = ResourceLoader.load(PLANT_FOOD_TEX_PATH)
	if res is Texture2D:
		var tex: Texture2D = res as Texture2D
		if tex.get_width() > 0 and tex.get_height() > 0:
			_sprite = Sprite2D.new()
			_sprite.name = "LeafSprite"
			_sprite.texture = tex
			var max_dim: float = float(maxi(tex.get_width(), tex.get_height()))
			var target_scale: float = 76.0 / maxf(max_dim, 1.0)
			_sprite.scale = Vector2(target_scale, target_scale)
			add_child(_sprite)
			_use_sprite = true
