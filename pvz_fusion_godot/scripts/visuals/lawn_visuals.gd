class_name LawnVisuals
extends Node2D

## Sunlit PvZ2-styled widescreen backyard renderer extending cleanly past 1920x1080
## for iPhone 19.5:9 and iPad 4:3 expand overscan, plus interactive tile highlights
## (valid emerald, golden fusion shader + PlantRig ghost preview, crimson invalid, shovel).
## Animated highlight drawing runs on a lightweight child overlay so highlighting
## never redraws the static backyard every frame.

const FUSION_AURA_SHADER: Shader = preload("res://assets/shaders/fusion_aura.gdshader")
const PLANT_RIG_SCRIPT: GDScript = preload("res://scripts/visuals/plant_rig.gd")
const PAINTED_LAWN_PATH: String = "res://assets/art/lawn/modern_day_lawn.png"

const WORLD_MIN: Vector2 = Vector2(-600.0, -340.0)
const WORLD_MAX: Vector2 = Vector2(2700.0, 1480.0)
const BACKDROP_WORLD_ORIGIN: Vector2 = Vector2(-400.0, -200.0)
const BACKDROP_WORLD_SIZE: Vector2 = Vector2(3000.0, 1480.0)

var _grid_origin: Vector2 = Vector2(360.0, 175.0)
var _cell_size: Vector2 = Vector2(142.0, 175.0)
var _rows: int = 5
var _cols: int = 9

var _highlight_lane: int = -1
var _highlight_col: int = -1
var _highlight_state: String = "none"
var _preview_plant_id: String = ""
var _pulse_time: float = 0.0

var _backdrop_sprite: Sprite2D = null
var _has_painted_backdrop: bool = false
var _highlight_layer: Node2D = null
var _highlight_overlay: _TileHighlightOverlay = null
var _fusion_tile_rect: ColorRect = null
var _fusion_tile_mat: ShaderMaterial = null
var _ghost_rig: PlantRig = null
var _fuse_badge: Label = null


class _TileHighlightOverlay extends Node2D:
	var owner_visuals: LawnVisuals = null

	func _draw() -> void:
		if owner_visuals != null:
			owner_visuals._draw_tile_highlight_on(self)


func _ready() -> void:
	z_index = -10
	_ensure_painted_backdrop()
	_ensure_highlight_nodes()
	queue_redraw()


func configure_grid(origin: Vector2, cell_size: Vector2, rows: int, cols: int) -> void:
	if origin.is_finite():
		_grid_origin = origin
	if cell_size.is_finite() and cell_size.x > 0.0 and cell_size.y > 0.0:
		_cell_size = cell_size
	_rows = maxi(rows, 1)
	_cols = maxi(cols, 1)
	_refresh_highlight_visuals()
	queue_redraw()
	if _highlight_overlay != null:
		_highlight_overlay.queue_redraw()


func get_backdrop_world_bounds() -> Rect2:
	return Rect2(BACKDROP_WORLD_ORIGIN, BACKDROP_WORLD_SIZE)


func set_tile_highlight(lane: int, col: int, state: String, preview_plant_id: String = "") -> void:
	_ensure_highlight_nodes()
	if state == "none" or lane < 0 or lane >= _rows or col < 0 or col >= _cols:
		clear_tile_highlight()
		return
	var preview_changed: bool = (preview_plant_id != _preview_plant_id) or (_highlight_state != state)
	_highlight_lane = lane
	_highlight_col = col
	_highlight_state = state
	_preview_plant_id = preview_plant_id
	_refresh_highlight_visuals(preview_changed)
	if _highlight_overlay != null:
		_highlight_overlay.visible = true
		_highlight_overlay.queue_redraw()


func clear_tile_highlight() -> void:
	_highlight_lane = -1
	_highlight_col = -1
	_highlight_state = "none"
	_preview_plant_id = ""
	if _fusion_tile_rect != null:
		_fusion_tile_rect.visible = false
	if _ghost_rig != null:
		_ghost_rig.visible = false
	if _fuse_badge != null:
		_fuse_badge.visible = false
	if _highlight_overlay != null:
		_highlight_overlay.visible = false
		_highlight_overlay.queue_redraw()


func _process(delta: float) -> void:
	if _highlight_state == "none":
		return
	_pulse_time += delta
	if _fuse_badge != null and _fuse_badge.visible:
		var cell_center: Vector2 = _get_cell_center(_highlight_lane, _highlight_col)
		var bob: float = sin(_pulse_time * 7.2) * 5.0
		_fuse_badge.position = cell_center + Vector2(-70.0, -_cell_size.y * 0.56 + bob)
		var sc: float = 1.0 + sin(_pulse_time * 6.0) * 0.06
		_fuse_badge.scale = Vector2(sc, sc)
	if _highlight_overlay != null:
		_highlight_overlay.queue_redraw()


func _ensure_painted_backdrop() -> void:
	if _backdrop_sprite != null:
		return
	if not ResourceLoader.exists(PAINTED_LAWN_PATH):
		_has_painted_backdrop = false
		return
	var loaded: Resource = ResourceLoader.load(PAINTED_LAWN_PATH)
	if loaded is Texture2D:
		var tex: Texture2D = loaded as Texture2D
		if tex.get_width() > 0 and tex.get_height() > 0:
			_backdrop_sprite = Sprite2D.new()
			_backdrop_sprite.name = "ModernDayLawnBackdrop"
			_backdrop_sprite.texture = tex
			_backdrop_sprite.centered = false
			_backdrop_sprite.position = BACKDROP_WORLD_ORIGIN
			_backdrop_sprite.scale = Vector2(
				BACKDROP_WORLD_SIZE.x / float(tex.get_width()),
				BACKDROP_WORLD_SIZE.y / float(tex.get_height())
			)
			# Relative z_index = 0 draws cleanly ON TOP of LawnVisuals._draw() overscan fill
			# and well beneath _highlight_layer (z_index = 18) and lawn entities (LawnVisuals z_index = -10).
			_backdrop_sprite.z_index = 0
			add_child(_backdrop_sprite)
			_has_painted_backdrop = true


func _ensure_highlight_nodes() -> void:
	if _highlight_layer != null:
		return

	_highlight_layer = Node2D.new()
	_highlight_layer.name = "TileHighlightLayer"
	_highlight_layer.z_index = 18
	add_child(_highlight_layer)

	_highlight_overlay = _TileHighlightOverlay.new()
	_highlight_overlay.name = "TileHighlightOverlay"
	_highlight_overlay.owner_visuals = self
	_highlight_overlay.visible = false
	_highlight_layer.add_child(_highlight_overlay)

	_fusion_tile_mat = ShaderMaterial.new()
	_fusion_tile_mat.shader = FUSION_AURA_SHADER
	_fusion_tile_mat.set_shader_parameter(&"_Mode", 0)
	_fusion_tile_mat.set_shader_parameter(&"_AuraColor", Color(1.0, 0.84, 0.16, 1.0))
	_fusion_tile_mat.set_shader_parameter(&"_CoreColor", Color(1.0, 0.99, 0.74, 1.0))
	_fusion_tile_mat.set_shader_parameter(&"_PulseSpeed", 4.8)
	_fusion_tile_mat.set_shader_parameter(&"_Intensity", 1.28)
	_fusion_tile_mat.set_shader_parameter(&"_RimWidth", 0.15)
	_fusion_tile_mat.set_shader_parameter(&"_ShimmerSpeed", 3.4)

	_fusion_tile_rect = ColorRect.new()
	_fusion_tile_rect.name = "FusionAuraTile"
	_fusion_tile_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fusion_tile_rect.material = _fusion_tile_mat
	_fusion_tile_rect.visible = false
	_highlight_layer.add_child(_fusion_tile_rect)

	var rig_raw: Variant = PLANT_RIG_SCRIPT.new()
	if rig_raw is PlantRig:
		_ghost_rig = rig_raw as PlantRig
		_ghost_rig.name = "FusionGhostPreview"
		_ghost_rig.visible = false
		_highlight_layer.add_child(_ghost_rig)

	_fuse_badge = Label.new()
	_fuse_badge.name = "FuseBadge"
	_fuse_badge.text = "FUSE!"
	_fuse_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fuse_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fuse_badge.custom_minimum_size = Vector2(140.0, 34.0)
	_fuse_badge.size = Vector2(140.0, 34.0)
	_fuse_badge.pivot_offset = Vector2(70.0, 17.0)
	_fuse_badge.add_theme_font_size_override("font_size", 24)
	_fuse_badge.add_theme_color_override("font_color", Color(1.0, 0.96, 0.36, 1.0))
	_fuse_badge.add_theme_color_override("font_outline_color", Color(0.28, 0.12, 0.02, 0.96))
	_fuse_badge.add_theme_constant_override("outline_size", 6)
	_fuse_badge.visible = false
	_highlight_layer.add_child(_fuse_badge)


func _refresh_highlight_visuals(rebuild_ghost: bool = false) -> void:
	if _fusion_tile_rect == null:
		return
	if _highlight_state == "fusion":
		var tile_rect: Rect2 = _get_cell_rect(_highlight_lane, _highlight_col)
		_fusion_tile_rect.position = tile_rect.position
		_fusion_tile_rect.size = tile_rect.size
		_fusion_tile_mat.set_shader_parameter(&"_AuraColor", Color(1.0, 0.84, 0.16, 1.0))
		_fusion_tile_mat.set_shader_parameter(&"_CoreColor", Color(1.0, 0.99, 0.74, 1.0))
		_fusion_tile_rect.visible = true
		if _fuse_badge != null:
			_fuse_badge.text = "FUSE!"
			_fuse_badge.add_theme_color_override("font_color", Color(1.0, 0.96, 0.36, 1.0))
			_fuse_badge.visible = true
			_fuse_badge.position = _get_cell_center(_highlight_lane, _highlight_col) + Vector2(-70.0, -_cell_size.y * 0.56)
		if _ghost_rig != null:
			_ghost_rig.position = _get_cell_center(_highlight_lane, _highlight_col)
			if not _preview_plant_id.is_empty():
				if rebuild_ghost:
					var preview_data: PlantData = _resolve_preview_plant_data(_preview_plant_id)
					_ghost_rig.setup(preview_data)
					_ghost_rig.set_ghost_mode(true, Color(1.0, 0.92, 0.35, 0.72))
				_ghost_rig.visible = true
			else:
				_ghost_rig.visible = false
	elif _highlight_state == "plant_food":
		var pf_rect: Rect2 = _get_cell_rect(_highlight_lane, _highlight_col)
		_fusion_tile_rect.position = pf_rect.position
		_fusion_tile_rect.size = pf_rect.size
		_fusion_tile_mat.set_shader_parameter(&"_AuraColor", Color(0.18, 1.0, 0.38, 1.0))
		_fusion_tile_mat.set_shader_parameter(&"_CoreColor", Color(0.78, 1.0, 0.82, 1.0))
		_fusion_tile_rect.visible = true
		if _fuse_badge != null:
			_fuse_badge.text = "PLANT FOOD!"
			_fuse_badge.add_theme_color_override("font_color", Color(0.45, 1.0, 0.58, 1.0))
			_fuse_badge.visible = true
			_fuse_badge.position = _get_cell_center(_highlight_lane, _highlight_col) + Vector2(-70.0, -_cell_size.y * 0.56)
		if _ghost_rig != null:
			_ghost_rig.visible = false
	else:
		_fusion_tile_rect.visible = false
		if _fuse_badge != null:
			_fuse_badge.visible = false
		if _ghost_rig != null:
			if _highlight_state == "valid" and not _preview_plant_id.is_empty():
				_ghost_rig.position = _get_cell_center(_highlight_lane, _highlight_col)
				if rebuild_ghost:
					var preview_data: PlantData = _resolve_preview_plant_data(_preview_plant_id)
					_ghost_rig.setup(preview_data)
					_ghost_rig.set_ghost_mode(true, Color(0.55, 1.0, 0.62, 0.55))
				_ghost_rig.visible = true
			else:
				_ghost_rig.visible = false


func _resolve_preview_plant_data(plant_id: String) -> PlantData:
	if is_inside_tree():
		var reg: Node = get_node_or_null("/root/FusionRegistry")
		if reg != null and reg.has_method(&"get_plant"):
			var found: Variant = reg.call(&"get_plant", plant_id)
			if found is PlantData:
				return found as PlantData
	var fallback: PlantData = PlantData.new()
	fallback.id = plant_id
	fallback.display_name = plant_id
	fallback.is_hybrid = (_highlight_state == "fusion")
	return fallback


func _get_cell_rect(lane: int, col: int) -> Rect2:
	var pos: Vector2 = _grid_origin + Vector2(float(col) * _cell_size.x, float(lane) * _cell_size.y)
	return Rect2(pos, _cell_size)


func _get_cell_center(lane: int, col: int) -> Vector2:
	return _grid_origin + Vector2((float(col) + 0.5) * _cell_size.x, (float(lane) + 0.5) * _cell_size.y)


# ------------------------------------------------------------------------------
# Static Sunlit PvZ2 Widescreen Yard Drawing (Only redrawn on grid change)
# ------------------------------------------------------------------------------

func _draw() -> void:
	var grid_w: float = float(_cols) * _cell_size.x
	var grid_h: float = float(_rows) * _cell_size.y
	var grid_rect: Rect2 = Rect2(_grid_origin, Vector2(grid_w, grid_h))

	# 1. Overscan lush backyard base fill (zero gray bars beyond 2600x1200 on ultra-wide / iPad!).
	draw_rect(Rect2(WORLD_MIN, WORLD_MAX - WORLD_MIN), Color(0.28, 0.56, 0.20, 1.0), true)

	if _has_painted_backdrop:
		# Sky & asphalt overscan extensions strictly outside the 2600x1200 painted canvas.
		draw_rect(Rect2(WORLD_MIN.x, WORLD_MIN.y, WORLD_MAX.x - WORLD_MIN.x, maxf(BACKDROP_WORLD_ORIGIN.y - WORLD_MIN.y + 8.0, 0.0)), Color(0.45, 0.78, 0.96, 1.0), true)
		var road_ext_x: float = BACKDROP_WORLD_ORIGIN.x + BACKDROP_WORLD_SIZE.x - 4.0
		if WORLD_MAX.x > road_ext_x:
			draw_rect(Rect2(road_ext_x, WORLD_MIN.y, WORLD_MAX.x - road_ext_x, WORLD_MAX.y - WORLD_MIN.y), Color(0.52, 0.52, 0.50, 1.0), true)
		return

	# 2. Bright sunlit sky strip & clouds above top hedge.
	var sky_bottom: float = _grid_origin.y - 34.0
	draw_rect(Rect2(WORLD_MIN.x, WORLD_MIN.y, WORLD_MAX.x - WORLD_MIN.x, sky_bottom - WORLD_MIN.y), Color(0.42, 0.78, 0.98, 1.0), true)
	draw_rect(Rect2(WORLD_MIN.x, sky_bottom - 95.0, WORLD_MAX.x - WORLD_MIN.x, 95.0), Color(0.68, 0.90, 1.0, 0.65), true)
	_draw_cloud(Vector2(240.0, sky_bottom - 110.0), 1.0)
	_draw_cloud(Vector2(820.0, sky_bottom - 135.0), 1.25)
	_draw_cloud(Vector2(1480.0, sky_bottom - 105.0), 0.95)
	_draw_cloud(Vector2(1980.0, sky_bottom - 128.0), 1.1)

	# Distant sunlit hills & leafy garden shrubs behind picket fence.
	var bush_x: float = WORLD_MIN.x
	var bush_idx: int = 0
	while bush_x < WORLD_MAX.x:
		var r: float = 52.0 + float(bush_idx % 3) * 14.0
		var b_col: Color = Color(0.22, 0.54, 0.17) if (bush_idx % 2 == 0) else Color(0.28, 0.62, 0.21)
		draw_circle(Vector2(bush_x, sky_bottom + 6.0), r, b_col)
		bush_x += 78.0
		bush_idx += 1

	# Crisp PvZ white picket fence across top horizon!
	var fence_y: float = _grid_origin.y - 42.0
	draw_rect(Rect2(WORLD_MIN.x, fence_y - 48.0, WORLD_MAX.x - WORLD_MIN.x, 12.0), Color(0.86, 0.85, 0.78), true)
	draw_rect(Rect2(WORLD_MIN.x, fence_y - 16.0, WORLD_MAX.x - WORLD_MIN.x, 12.0), Color(0.82, 0.80, 0.72), true)
	var px: float = WORLD_MIN.x
	while px < WORLD_MAX.x:
		var picket: PackedVector2Array = PackedVector2Array([
			Vector2(px, fence_y + 8.0),
			Vector2(px, fence_y - 54.0),
			Vector2(px + 13.0, fence_y - 68.0),
			Vector2(px + 26.0, fence_y - 54.0),
			Vector2(px + 26.0, fence_y + 8.0),
		])
		draw_colored_polygon(picket, Color(0.96, 0.95, 0.89))
		draw_line(Vector2(px + 26.0, fence_y - 54.0), Vector2(px + 26.0, fence_y + 8.0), Color(0.70, 0.68, 0.60), 2.2)
		px += 42.0

	# Top flowerbed soil trim separating fence & lawn.
	draw_rect(Rect2(WORLD_MIN.x, _grid_origin.y - 34.0, WORLD_MAX.x - WORLD_MIN.x, 34.0), Color(0.36, 0.24, 0.14), true)
	draw_rect(Rect2(WORLD_MIN.x, _grid_origin.y - 10.0, WORLD_MAX.x - WORLD_MIN.x, 10.0), Color(0.24, 0.48, 0.14), true)

	# 3. Left House Porch, Doorway & Cobblestone Patio (mower staging strip!).
	var porch_right: float = _grid_origin.x - 16.0
	draw_rect(Rect2(WORLD_MIN.x, _grid_origin.y - 14.0, porch_right - WORLD_MIN.x, grid_h + 28.0), Color(0.76, 0.72, 0.64), true)
	for row_i: int in range(_rows + 1):
		var sy: float = _grid_origin.y + float(row_i) * _cell_size.y
		draw_line(Vector2(WORLD_MIN.x, sy), Vector2(porch_right, sy), Color(0.58, 0.54, 0.46, 0.65), 3.0)
	draw_rect(Rect2(porch_right - 14.0, _grid_origin.y - 14.0, 18.0, grid_h + 28.0), Color(0.86, 0.82, 0.74), true)
	draw_line(Vector2(porch_right + 4.0, _grid_origin.y - 14.0), Vector2(porch_right + 4.0, grid_rect.end.y + 14.0), Color(0.26, 0.38, 0.14), 4.0)

	# Cozy warm wood house wall & porch steps on far left edge.
	var house_edge: float = _grid_origin.x - 185.0
	draw_rect(Rect2(WORLD_MIN.x, WORLD_MIN.y, house_edge - WORLD_MIN.x, WORLD_MAX.y - WORLD_MIN.y), Color(0.92, 0.86, 0.72), true)
	var clap_y: float = _grid_origin.y - 40.0
	while clap_y < grid_rect.end.y + 140.0:
		draw_line(Vector2(WORLD_MIN.x, clap_y), Vector2(house_edge, clap_y), Color(0.76, 0.68, 0.54), 2.5)
		clap_y += 32.0
	var door_y: float = _grid_origin.y + grid_h * 0.5
	draw_rect(Rect2(house_edge - 24.0, door_y - 110.0, 34.0, 220.0), Color(0.48, 0.28, 0.14), true)
	draw_rect(Rect2(house_edge + 10.0, door_y - 74.0, 52.0, 148.0), Color(0.72, 0.48, 0.24), true)
	draw_rect(Rect2(house_edge + 18.0, door_y - 64.0, 36.0, 128.0), Color(0.82, 0.60, 0.34), true)

	# 4. Right Sidewalk Curb, Grass Verge & Suburban Zombie Approach Street!
	var street_left: float = grid_rect.end.x + 14.0
	draw_rect(Rect2(street_left, _grid_origin.y - 24.0, 96.0, grid_h + 48.0), Color(0.84, 0.80, 0.70), true)
	draw_rect(Rect2(street_left, _grid_origin.y - 24.0, 10.0, grid_h + 48.0), Color(0.94, 0.91, 0.84), true)
	for r_i: int in range(_rows + 1):
		var cy: float = _grid_origin.y + float(r_i) * _cell_size.y
		draw_line(Vector2(street_left, cy), Vector2(street_left + 96.0, cy), Color(0.64, 0.60, 0.52), 2.8)
	var road_x: float = street_left + 96.0
	draw_rect(Rect2(road_x, _grid_origin.y - 34.0, WORLD_MAX.x - road_x, WORLD_MAX.y - (_grid_origin.y - 34.0)), Color(0.32, 0.34, 0.38), true)
	draw_rect(Rect2(road_x, _grid_origin.y - 34.0, 14.0, WORLD_MAX.y - (_grid_origin.y - 34.0)), Color(0.68, 0.65, 0.58), true)
	var dash_y: float = _grid_origin.y + 10.0
	while dash_y < grid_rect.end.y + 200.0:
		draw_rect(Rect2(road_x + 128.0, dash_y, 12.0, 56.0), Color(0.96, 0.82, 0.24, 0.72), true)
		dash_y += 110.0

	# 5. Playable 5x9 Vibrant Alternating Sunlit Lawn Grid!
	draw_rect(grid_rect.grow(10.0), Color(0.24, 0.48, 0.14), true)
	for lane: int in range(_rows):
		for col: int in range(_cols):
			var cell_rect: Rect2 = _get_cell_rect(lane, col)
			var is_light: bool = ((lane + col) % 2 == 0)
			var is_even_lane: bool = (lane % 2 == 0)
			var base_col: Color
			if is_light:
				base_col = Color(0.42, 0.80, 0.25) if is_even_lane else Color(0.38, 0.76, 0.23)
			else:
				base_col = Color(0.34, 0.70, 0.20) if is_even_lane else Color(0.31, 0.66, 0.18)
			draw_rect(cell_rect, base_col, true)
			draw_rect(Rect2(cell_rect.position, Vector2(cell_rect.size.x, 4.0)), Color(0.74, 0.96, 0.48, 0.16), true)
			_draw_grass_tuft(cell_rect, lane, col)

	draw_rect(grid_rect, Color(0.20, 0.44, 0.12, 0.70), false, 4.0)

	# 6. Bottom garden hedge trim (clean 4:3 iPad expand overscan!).
	var bottom_y: float = grid_rect.end.y + 12.0
	draw_rect(Rect2(WORLD_MIN.x, bottom_y, WORLD_MAX.x - WORLD_MIN.x, 18.0), Color(0.24, 0.48, 0.14), true)
	draw_rect(Rect2(WORLD_MIN.x, bottom_y + 18.0, WORLD_MAX.x - WORLD_MIN.x, WORLD_MAX.y - (bottom_y + 18.0)), Color(0.20, 0.44, 0.13), true)


# ------------------------------------------------------------------------------
# Lightweight Per-Frame Highlight Drawing (Isolated on _highlight_overlay)
# ------------------------------------------------------------------------------

func _draw_tile_highlight_on(canvas: Node2D) -> void:
	if _highlight_state == "none" or _highlight_lane < 0 or _highlight_col < 0:
		return
	var grid_rect: Rect2 = Rect2(_grid_origin, Vector2(float(_cols) * _cell_size.x, float(_rows) * _cell_size.y))
	var cell_rect: Rect2 = _get_cell_rect(_highlight_lane, _highlight_col)
	var pulse: float = 0.5 + 0.5 * sin(_pulse_time * 8.0)

	var guide_col: Color = Color(1.0, 1.0, 1.0, 0.14)
	if _highlight_state == "valid":
		guide_col = Color(0.45, 1.0, 0.55, 0.14)
	elif _highlight_state == "fusion":
		guide_col = Color(1.0, 0.88, 0.24, 0.18 + 0.06 * pulse)
	elif _highlight_state == "plant_food":
		guide_col = Color(0.24, 1.0, 0.44, 0.20 + 0.08 * pulse)
	elif _highlight_state == "invalid":
		guide_col = Color(1.0, 0.28, 0.24, 0.12)
	elif _highlight_state == "shovel":
		guide_col = Color(1.0, 0.60, 0.18, 0.15)

	var row_strip: Rect2 = Rect2(grid_rect.position.x, cell_rect.position.y, grid_rect.size.x, cell_rect.size.y)
	var col_strip: Rect2 = Rect2(cell_rect.position.x, grid_rect.position.y, cell_rect.size.x, grid_rect.size.y)
	canvas.draw_rect(row_strip, guide_col, true)
	canvas.draw_rect(col_strip, guide_col, true)

	match _highlight_state:
		"valid":
			canvas.draw_rect(cell_rect.grow(-3.0), Color(0.24, 0.96, 0.42, 0.24 + 0.10 * pulse), true)
			canvas.draw_rect(cell_rect.grow(-3.0), Color(0.62, 1.0, 0.68, 0.95), false, 5.0)
			_draw_corner_brackets_on(canvas, cell_rect.grow(-10.0), Color(0.92, 1.0, 0.88, 0.95), 18.0, 4.0)
		"fusion":
			_draw_corner_brackets_on(canvas, cell_rect.grow(-4.0), Color(1.0, 0.98, 0.62, 0.98), 22.0, 5.0)
		"plant_food":
			_draw_corner_brackets_on(canvas, cell_rect.grow(-4.0), Color(0.56, 1.0, 0.66, 0.98), 24.0, 5.5)
		"invalid":
			canvas.draw_rect(cell_rect.grow(-3.0), Color(0.95, 0.16, 0.16, 0.32 + 0.08 * pulse), true)
			canvas.draw_rect(cell_rect.grow(-3.0), Color(1.0, 0.36, 0.34, 0.95), false, 5.0)
			var c: Vector2 = cell_rect.get_center()
			var r: float = minf(cell_rect.size.x, cell_rect.size.y) * 0.24
			canvas.draw_line(c + Vector2(-r, -r), c + Vector2(r, r), Color(1.0, 0.88, 0.86, 0.92), 8.0, true)
			canvas.draw_line(c + Vector2(r, -r), c + Vector2(-r, r), Color(1.0, 0.88, 0.86, 0.92), 8.0, true)
		"shovel":
			canvas.draw_rect(cell_rect.grow(-3.0), Color(1.0, 0.48, 0.14, 0.28 + 0.12 * pulse), true)
			canvas.draw_rect(cell_rect.grow(-3.0), Color(1.0, 0.78, 0.24, 0.95), false, 5.0)
			_draw_corner_brackets_on(canvas, cell_rect.grow(-10.0), Color(1.0, 0.94, 0.62, 0.95), 20.0, 4.5)


func _draw_corner_brackets_on(canvas: Node2D, rect: Rect2, col: Color, arm: float, width: float) -> void:
	var x0: float = rect.position.x
	var y0: float = rect.position.y
	var x1: float = rect.end.x
	var y1: float = rect.end.y
	canvas.draw_line(Vector2(x0, y0 + arm), Vector2(x0, y0), col, width, true)
	canvas.draw_line(Vector2(x0, y0), Vector2(x0 + arm, y0), col, width, true)
	canvas.draw_line(Vector2(x1 - arm, y0), Vector2(x1, y0), col, width, true)
	canvas.draw_line(Vector2(x1, y0), Vector2(x1, y0 + arm), col, width, true)
	canvas.draw_line(Vector2(x0, y1 - arm), Vector2(x0, y1), col, width, true)
	canvas.draw_line(Vector2(x0, y1), Vector2(x0 + arm, y1), col, width, true)
	canvas.draw_line(Vector2(x1 - arm, y1), Vector2(x1, y1), col, width, true)
	canvas.draw_line(Vector2(x1, y1), Vector2(x1, y1 - arm), col, width, true)


func _draw_cloud(center: Vector2, scale_f: float) -> void:
	var c_col: Color = Color(1.0, 1.0, 1.0, 0.86)
	draw_circle(center + Vector2(-38.0, 6.0) * scale_f, 28.0 * scale_f, c_col)
	draw_circle(center + Vector2(0.0, -8.0) * scale_f, 38.0 * scale_f, c_col)
	draw_circle(center + Vector2(40.0, 6.0) * scale_f, 30.0 * scale_f, c_col)


func _draw_grass_tuft(cell_rect: Rect2, lane: int, col: int) -> void:
	var seed_val: int = (lane * 17 + col * 31) % 11
	var anchor: Vector2 = cell_rect.position + Vector2(
		cell_rect.size.x * (0.18 + float(seed_val % 5) * 0.15),
		cell_rect.size.y * (0.24 + float((seed_val * 3) % 4) * 0.16)
	)
	var blade_col: Color = Color(0.24, 0.56, 0.14, 0.45)
	draw_line(anchor, anchor + Vector2(-5.0, -10.0), blade_col, 2.2, true)
	draw_line(anchor, anchor + Vector2(1.0, -13.0), blade_col, 2.2, true)
	draw_line(anchor, anchor + Vector2(6.0, -9.0), blade_col, 2.2, true)
	if seed_val == 2 or seed_val == 7:
		draw_circle(anchor + Vector2(14.0, 8.0), 4.0, Color(1.0, 1.0, 0.95, 0.72))
		draw_circle(anchor + Vector2(14.0, 8.0), 1.8, Color(1.0, 0.84, 0.18, 0.85))
