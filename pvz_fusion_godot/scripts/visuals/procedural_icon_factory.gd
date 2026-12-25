class_name ProceduralIconFactory
extends RefCounted

## Generates and caches crisp, vibrant PvZ2-styled procedural ImageTexture icons
## for all 16 plants/fusions and all 8 zombies (used by Seed Packets & Fusion Almanac).

const DEFAULT_SIZE: int = 96
const MIN_SIZE: int = 24
const MAX_SIZE: int = 256

# Plain Dictionary (Godot 4.3/4.4 compatible) storing WeakRefs to ImageTextures
# so cached icons are shared across UI cards without ever leaking RIDs on exit.
static var _icon_cache: Dictionary = {}


static func get_plant_icon(plant_id: String, size: int = DEFAULT_SIZE) -> Texture2D:
	var s: int = clampi(size, MIN_SIZE, MAX_SIZE)
	var painted_path: String = "res://assets/art/plants/%s.png" % plant_id
	if ResourceLoader.exists(painted_path):
		var loaded: Resource = ResourceLoader.load(painted_path)
		if loaded is Texture2D:
			return loaded as Texture2D

	var key: String = "plant:%s:%d" % [plant_id, s]
	var cached: Texture2D = _get_cached_texture(key)
	if cached != null:
		return cached

	var img: Image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	var is_hybrid: bool = _is_hybrid_plant(plant_id)
	var is_tier2: bool = (plant_id == "super_cherry_shooter")
	_paint_card_backdrop(img, s, is_hybrid, is_tier2, false)
	_draw_plant_portrait(img, s, plant_id)
	if is_hybrid:
		_draw_sparkle_star(img, float(s) * 0.84, float(s) * 0.16, float(s) * 0.11, Color(1.0, 0.96, 0.45, 1.0))

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_icon_cache[key] = weakref(tex)
	return tex


static func get_zombie_icon(zombie_id: String, size: int = DEFAULT_SIZE) -> Texture2D:
	var s: int = clampi(size, MIN_SIZE, MAX_SIZE)
	var painted_path: String = "res://assets/art/zombies/%s.png" % zombie_id
	if ResourceLoader.exists(painted_path):
		var loaded: Resource = ResourceLoader.load(painted_path)
		if loaded is Texture2D:
			return loaded as Texture2D

	var key: String = "zombie:%s:%d" % [zombie_id, s]
	var cached: Texture2D = _get_cached_texture(key)
	if cached != null:
		return cached

	var img: Image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	var is_hybrid: bool = (zombie_id == "peashooter_zombie" or zombie_id == "wall_nut_zombie" or zombie_id == "cherry_nut_zombie")
	_paint_card_backdrop(img, s, is_hybrid, false, true)
	_draw_zombie_portrait(img, s, zombie_id)
	if is_hybrid:
		_draw_sparkle_star(img, float(s) * 0.84, float(s) * 0.16, float(s) * 0.10, Color(0.75, 1.0, 0.42, 1.0))

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_icon_cache[key] = weakref(tex)
	return tex


static func get_ui_icon(icon_id: String, size: int = DEFAULT_SIZE) -> Texture2D:
	var s: int = clampi(size, MIN_SIZE, MAX_SIZE)
	var resolved_name: String = icon_id.strip_edges().to_lower()
	match resolved_name:
		"sun", "sun_orb":
			resolved_name = "sun_orb"
		"plant_food", "plant_food_leaf", "leaf":
			resolved_name = "plant_food_leaf"
		"mower", "lawn_mower":
			resolved_name = "lawn_mower"
		"shovel":
			resolved_name = "shovel"
		"zombie_head":
			resolved_name = "zombie_head"

	var png_path: String = "res://assets/art/ui/%s.png" % resolved_name
	if ResourceLoader.exists(png_path):
		var loaded: Resource = ResourceLoader.load(png_path)
		if loaded is Texture2D:
			return loaded as Texture2D

	var key: String = "ui:%s:%d" % [resolved_name, s]
	var cached: Texture2D = _get_cached_texture(key)
	if cached != null:
		return cached

	var img: Image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	_draw_ui_icon(img, float(s), resolved_name)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_icon_cache[key] = weakref(tex)
	return tex


static func clear_cache() -> void:
	_icon_cache.clear()


static func _get_cached_texture(key: String) -> Texture2D:
	if not _icon_cache.has(key):
		return null
	var ref_raw: Variant = _icon_cache.get(key, null)
	if ref_raw is WeakRef:
		var target: Variant = (ref_raw as WeakRef).get_ref()
		if target is Texture2D:
			return target as Texture2D
	_icon_cache.erase(key)
	return null


static func _is_hybrid_plant(plant_id: String) -> bool:
	return not (
		plant_id == "peashooter"
		or plant_id == "sunflower"
		or plant_id == "wall_nut"
		or plant_id == "potato_mine"
		or plant_id == "cherry_bomb"
	)


# ------------------------------------------------------------------------------
# Card Backdrop & Soft Vignette
# ------------------------------------------------------------------------------

static func _paint_card_backdrop(img: Image, s: int, is_hybrid: bool, is_tier2: bool, is_zombie: bool) -> void:
	var top_col: Color
	var bot_col: Color
	var border_col: Color
	if is_zombie:
		top_col = Color(0.26, 0.24, 0.42, 1.0) if not is_hybrid else Color(0.36, 0.20, 0.44, 1.0)
		bot_col = Color(0.16, 0.28, 0.22, 1.0)
		border_col = Color(0.54, 0.48, 0.72, 1.0) if not is_hybrid else Color(0.88, 0.72, 0.28, 1.0)
	elif is_tier2:
		top_col = Color(0.72, 0.18, 0.16, 1.0)
		bot_col = Color(0.98, 0.64, 0.16, 1.0)
		border_col = Color(1.0, 0.90, 0.34, 1.0)
	elif is_hybrid:
		top_col = Color(0.98, 0.80, 0.22, 1.0)
		bot_col = Color(0.42, 0.74, 0.22, 1.0)
		border_col = Color(1.0, 0.92, 0.36, 1.0)
	else:
		top_col = Color(0.56, 0.86, 0.98, 1.0)
		bot_col = Color(0.36, 0.76, 0.24, 1.0)
		border_col = Color(0.84, 0.74, 0.46, 1.0)

	var fs: float = float(s)
	var corner_r: float = fs * 0.12
	var border_w: float = maxf(fs * 0.04, 2.0)

	for y: int in range(s):
		var ty: float = float(y) / maxf(fs - 1.0, 1.0)
		var bg: Color = top_col.lerp(bot_col, clampf(ty * 1.12, 0.0, 1.0))
		for x: int in range(s):
			var dx: float = maxf(absf(float(x) + 0.5 - fs * 0.5) - (fs * 0.5 - corner_r), 0.0)
			var dy: float = maxf(absf(float(y) + 0.5 - fs * 0.5) - (fs * 0.5 - corner_r), 0.0)
			var dist: float = sqrt(dx * dx + dy * dy) - corner_r
			if dist > 0.7:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
				continue
			var edge_a: float = clampf(0.5 - dist, 0.0, 1.0)
			var col: Color = bg
			# Soft radial sunlit glow in center.
			var cx: float = (float(x) - fs * 0.5) / (fs * 0.5)
			var cy: float = (float(y) - fs * 0.45) / (fs * 0.5)
			var glow: float = clampf(1.0 - (cx * cx + cy * cy) * 0.75, 0.0, 1.0)
			col = col.lightened(glow * 0.16)
			if dist > -border_w:
				col = border_col
			col.a = edge_a
			img.set_pixel(x, y, col)


# ------------------------------------------------------------------------------
# Plant Portraits (All 16 Species)
# ------------------------------------------------------------------------------

static func _draw_plant_portrait(img: Image, s: int, plant_id: String) -> void:
	var f: float = float(s)
	match plant_id:
		"peashooter":
			_icon_shooter(img, f, Color(0.45, 0.88, 0.22), Color(0.26, 0.66, 0.12), Color(0.11, 0.25, 0.07), false, false, false)
		"sunflower":
			_icon_sunflower(img, f)
		"wall_nut":
			_icon_nut(img, f, Color(0.76, 0.52, 0.27), Color(0.94, 0.76, 0.50), Color(0.24, 0.14, 0.06), false, false, false, false)
		"potato_mine":
			_icon_mine(img, f, Color(0.80, 0.58, 0.32), Color(1.0, 0.22, 0.16), false, false, false)
		"cherry_bomb":
			_icon_cherry_bomb(img, f, false)
		"pea_sunflower":
			_icon_shooter(img, f, Color(0.60, 0.88, 0.20), Color(0.32, 0.68, 0.12), Color(0.14, 0.26, 0.06), true, false, false)
		"pea_nut":
			_icon_nut(img, f, Color(0.74, 0.52, 0.28), Color(0.92, 0.76, 0.48), Color(0.24, 0.14, 0.06), true, false, false, false)
		"cherry_shooter":
			_icon_shooter(img, f, Color(0.92, 0.18, 0.30), Color(0.60, 0.08, 0.16), Color(0.28, 0.05, 0.08), false, true, false)
		"cherry_nut":
			_icon_nut(img, f, Color(0.86, 0.16, 0.26), Color(1.0, 0.56, 0.60), Color(0.28, 0.05, 0.08), false, true, false, false)
		"potato_nut":
			_icon_nut(img, f, Color(0.74, 0.53, 0.30), Color(0.90, 0.74, 0.50), Color(0.24, 0.14, 0.06), false, false, false, true)
		"sun_nut":
			_icon_nut(img, f, Color(0.90, 0.68, 0.22), Color(1.0, 0.92, 0.54), Color(0.28, 0.16, 0.05), false, false, true, false)
		"sun_bomb":
			_icon_cherry_bomb(img, f, true)
		"pea_mine":
			_icon_mine(img, f, Color(0.52, 0.84, 0.22), Color(1.0, 0.26, 0.18), true, false, false)
		"sun_mine":
			_icon_mine(img, f, Color(0.94, 0.74, 0.24), Color(1.0, 0.90, 0.22), false, true, false)
		"cherry_mine":
			_icon_mine(img, f, Color(0.88, 0.18, 0.28), Color(1.0, 0.22, 0.14), false, false, true)
		"super_cherry_shooter":
			_icon_shooter(img, f, Color(0.84, 0.10, 0.22), Color(0.52, 0.04, 0.12), Color(0.26, 0.04, 0.07), false, true, true)
		_:
			_icon_shooter(img, f, Color(0.45, 0.86, 0.30), Color(0.26, 0.64, 0.14), Color(0.11, 0.25, 0.07), true, false, false)


static func _icon_shooter(
	img: Image,
	f: float,
	head_col: Color,
	shade_col: Color,
	outline: Color,
	with_petals: bool,
	with_cherry: bool,
	is_super: bool
) -> void:
	# Stem & base leaves.
	_draw_capsule(img, f * 0.44, f * 0.88, f * 0.44, f * 0.56, f * 0.055, Color(0.30, 0.74, 0.16), outline, f * 0.025)
	_draw_outlined_ellipse(img, f * 0.32, f * 0.84, f * 0.17, f * 0.075, Color(0.26, 0.70, 0.15), outline, f * 0.024)
	_draw_outlined_ellipse(img, f * 0.58, f * 0.84, f * 0.17, f * 0.075, Color(0.34, 0.78, 0.19), outline, f * 0.024)

	if with_petals:
		_draw_petal_ring(img, f * 0.44, f * 0.45, f * 0.28, 12, Color(1.0, 0.78, 0.10), Color(1.0, 0.92, 0.26), Color(0.28, 0.16, 0.04))

	if with_cherry:
		_draw_capsule(img, f * 0.44, f * 0.26, f * 0.50, f * 0.12, f * 0.035, Color(0.32, 0.78, 0.18), Color(0.12, 0.28, 0.08), f * 0.02)
		_draw_outlined_ellipse(img, f * 0.60, f * 0.16, f * 0.10, f * 0.05, Color(0.38, 0.84, 0.22), Color(0.12, 0.28, 0.08), f * 0.02)
		if is_super:
			_draw_outlined_ellipse(img, f * 0.26, f * 0.38, f * 0.15, f * 0.14, shade_col, outline, f * 0.026)
			_draw_sparkle_star(img, f * 0.44, f * 0.18, f * 0.11, Color(1.0, 0.84, 0.18))
	else:
		_draw_outlined_ellipse(img, f * 0.20, f * 0.42, f * 0.12, f * 0.065, shade_col, outline, f * 0.024)

	# Main head & snout.
	var hr: float = f * (0.24 if is_super else 0.22)
	_draw_outlined_ellipse(img, f * 0.44, f * 0.45, hr, hr * 0.94, head_col, outline, f * 0.03)
	_draw_ellipse(img, f * 0.36, f * 0.36, hr * 0.38, hr * 0.24, head_col.lightened(0.45))

	# Flared cannon snout.
	_draw_capsule(img, f * 0.56, f * 0.46, f * 0.78, f * 0.46, f * (0.115 if is_super else 0.095), head_col, outline, f * 0.028)
	var rim_col: Color = Color(1.0, 0.86, 0.22) if (with_petals or is_super) else shade_col
	_draw_outlined_ellipse(img, f * 0.80, f * 0.46, f * 0.075, f * (0.145 if is_super else 0.125), rim_col, outline, f * 0.026)
	var cavity: Color = Color(1.0, 0.42, 0.12) if is_super else Color(0.08, 0.18, 0.06)
	_draw_ellipse(img, f * 0.81, f * 0.46, f * 0.042, f * 0.082, cavity)

	# Expressive eyes.
	_draw_icon_eye(img, f * 0.50, f * 0.38, f * 0.068, outline)
	_draw_icon_eye(img, f * 0.39, f * 0.39, f * 0.052, outline)
	if with_cherry:
		_draw_capsule(img, f * 0.34, f * 0.30, f * 0.57, f * 0.33, f * 0.024, outline, outline, 0.0)


static func _icon_sunflower(img: Image, f: float) -> void:
	var outline: Color = Color(0.28, 0.16, 0.05)
	_draw_capsule(img, f * 0.50, f * 0.88, f * 0.50, f * 0.62, f * 0.05, Color(0.32, 0.76, 0.18), Color(0.12, 0.28, 0.08), f * 0.024)
	_draw_outlined_ellipse(img, f * 0.36, f * 0.86, f * 0.15, f * 0.065, Color(0.28, 0.72, 0.16), Color(0.12, 0.28, 0.08), f * 0.022)
	_draw_outlined_ellipse(img, f * 0.64, f * 0.86, f * 0.15, f * 0.065, Color(0.34, 0.78, 0.20), Color(0.12, 0.28, 0.08), f * 0.022)
	_draw_petal_ring(img, f * 0.50, f * 0.46, f * 0.32, 14, Color(1.0, 0.72, 0.06), Color(1.0, 0.90, 0.22), outline)
	_draw_outlined_ellipse(img, f * 0.50, f * 0.46, f * 0.21, f * 0.20, Color(0.58, 0.36, 0.14), outline, f * 0.028)
	_draw_icon_eye(img, f * 0.42, f * 0.43, f * 0.052, outline)
	_draw_icon_eye(img, f * 0.58, f * 0.43, f * 0.052, outline)
	_draw_ellipse(img, f * 0.37, f * 0.51, f * 0.045, f * 0.026, Color(1.0, 0.56, 0.40, 0.82))
	_draw_ellipse(img, f * 0.63, f * 0.51, f * 0.045, f * 0.026, Color(1.0, 0.56, 0.40, 0.82))
	_draw_smile_curve(img, f * 0.50, f * 0.53, f * 0.085, f * 0.042, outline, f * 0.020)


static func _icon_nut(
	img: Image,
	f: float,
	body_col: Color,
	hi_col: Color,
	outline: Color,
	with_cannon: bool,
	with_cherry: bool,
	with_sun: bool,
	with_antenna: bool
) -> void:
	if with_sun:
		_draw_petal_ring(img, f * 0.50, f * 0.52, f * 0.36, 14, Color(1.0, 0.74, 0.08), Color(1.0, 0.92, 0.24), Color(0.28, 0.16, 0.05))
	if with_antenna:
		_draw_outlined_ellipse(img, f * 0.50, f * 0.82, f * 0.34, f * 0.10, Color(0.42, 0.27, 0.14), outline, f * 0.024)
		_draw_capsule(img, f * 0.50, f * 0.28, f * 0.50, f * 0.15, f * 0.026, Color(0.56, 0.58, 0.54), outline, f * 0.018)
		_draw_outlined_ellipse(img, f * 0.50, f * 0.14, f * 0.075, f * 0.075, Color(1.0, 0.22, 0.16), Color(0.32, 0.06, 0.06), f * 0.022)
	if with_cherry:
		_draw_capsule(img, f * 0.50, f * 0.24, f * 0.56, f * 0.10, f * 0.032, Color(0.32, 0.78, 0.18), Color(0.12, 0.28, 0.08), f * 0.02)
		_draw_outlined_ellipse(img, f * 0.65, f * 0.14, f * 0.10, f * 0.05, Color(0.38, 0.86, 0.22), Color(0.12, 0.28, 0.08), f * 0.02)

	var cx: float = f * (0.44 if with_cannon else 0.50)
	var cy: float = f * (0.55 if with_antenna else 0.54)
	_draw_outlined_ellipse(img, cx, cy, f * 0.28, f * (0.29 if with_antenna else 0.34), body_col, outline, f * 0.032)
	_draw_ellipse(img, cx - f * 0.08, cy - f * 0.10, f * 0.11, f * 0.14, Color(hi_col.r, hi_col.g, hi_col.b, 0.58))

	if with_cannon:
		_draw_capsule(img, f * 0.62, f * 0.52, f * 0.80, f * 0.52, f * 0.09, Color(0.42, 0.86, 0.22), Color(0.12, 0.26, 0.08), f * 0.025)
		_draw_outlined_ellipse(img, f * 0.82, f * 0.52, f * 0.065, f * 0.115, Color(0.28, 0.68, 0.14), Color(0.12, 0.26, 0.08), f * 0.024)
		_draw_ellipse(img, f * 0.83, f * 0.52, f * 0.035, f * 0.072, Color(0.08, 0.18, 0.06))

	_draw_icon_eye(img, cx - f * 0.09, cy - f * 0.05, f * 0.062, outline)
	_draw_icon_eye(img, cx + f * 0.09, cy - f * 0.05, f * 0.064, outline)
	_draw_smile_curve(img, cx, cy + f * 0.10, f * 0.075, f * 0.032, outline, f * 0.020)


static func _icon_mine(
	img: Image,
	f: float,
	spud_col: Color,
	bulb_col: Color,
	with_snout: bool,
	with_sun: bool,
	with_cherry: bool
) -> void:
	var outline: Color = Color(0.28, 0.06, 0.08) if with_cherry else Color(0.25, 0.15, 0.06)
	if with_sun:
		_draw_petal_ring(img, f * 0.50, f * 0.60, f * 0.34, 12, Color(1.0, 0.74, 0.08), Color(1.0, 0.92, 0.24), Color(0.28, 0.16, 0.05))
	_draw_outlined_ellipse(img, f * 0.50, f * 0.78, f * 0.36, f * 0.12, Color(0.42, 0.27, 0.14), Color(0.24, 0.14, 0.06), f * 0.024)
	_draw_capsule(img, f * 0.50, f * 0.42, f * 0.50, f * 0.22, f * 0.028, Color(0.56, 0.58, 0.52), outline, f * 0.02)
	_draw_outlined_ellipse(img, f * 0.50, f * 0.20, f * 0.085, f * 0.085, bulb_col, Color(0.32, 0.06, 0.06), f * 0.024)
	if with_cherry:
		_draw_outlined_ellipse(img, f * 0.64, f * 0.24, f * 0.10, f * 0.05, Color(0.36, 0.84, 0.20), Color(0.12, 0.28, 0.08), f * 0.02)

	var cx: float = f * (0.44 if with_snout else 0.50)
	_draw_outlined_ellipse(img, cx, f * 0.60, f * 0.27, f * 0.21, spud_col, outline, f * 0.03)
	_draw_ellipse(img, cx - f * 0.08, f * 0.52, f * 0.10, f * 0.06, Color(1.0, 0.94, 0.76, 0.52))
	if with_snout:
		_draw_capsule(img, f * 0.62, f * 0.60, f * 0.80, f * 0.60, f * 0.08, Color(0.45, 0.88, 0.22), Color(0.12, 0.26, 0.08), f * 0.024)
		_draw_outlined_ellipse(img, f * 0.82, f * 0.60, f * 0.06, f * 0.105, Color(0.28, 0.68, 0.14), Color(0.12, 0.26, 0.08), f * 0.022)
		_draw_ellipse(img, f * 0.83, f * 0.60, f * 0.032, f * 0.064, Color(0.08, 0.18, 0.06))

	_draw_icon_eye(img, cx - f * 0.09, f * 0.57, f * 0.058, outline)
	_draw_icon_eye(img, cx + f * 0.08, f * 0.57, f * 0.058, outline)
	_draw_smile_curve(img, cx, f * 0.68, f * 0.068, f * 0.030, outline, f * 0.018)


static func _icon_cherry_bomb(img: Image, f: float, is_sun_bomb: bool) -> void:
	var outline: Color = Color(0.28, 0.14, 0.04) if is_sun_bomb else Color(0.28, 0.05, 0.08)
	if is_sun_bomb:
		_draw_petal_ring(img, f * 0.50, f * 0.56, f * 0.40, 14, Color(1.0, 0.70, 0.08), Color(1.0, 0.94, 0.30), outline)
	_draw_capsule(img, f * 0.34, f * 0.48, f * 0.50, f * 0.18, f * 0.034, Color(0.32, 0.78, 0.18), Color(0.12, 0.28, 0.08), f * 0.02)
	_draw_capsule(img, f * 0.66, f * 0.52, f * 0.50, f * 0.18, f * 0.034, Color(0.36, 0.84, 0.22), Color(0.12, 0.28, 0.08), f * 0.02)
	_draw_outlined_ellipse(img, f * 0.62, f * 0.20, f * 0.11, f * 0.055, Color(0.38, 0.86, 0.22), Color(0.12, 0.28, 0.08), f * 0.02)

	var col_l: Color = Color(1.0, 0.58, 0.12) if is_sun_bomb else Color(0.88, 0.12, 0.22)
	var col_r: Color = Color(1.0, 0.74, 0.16) if is_sun_bomb else Color(0.95, 0.18, 0.28)
	_draw_outlined_ellipse(img, f * 0.34, f * 0.62, f * 0.21, f * 0.20, col_l, outline, f * 0.028)
	_draw_outlined_ellipse(img, f * 0.67, f * 0.65, f * 0.19, f * 0.18, col_r, outline, f * 0.028)
	_draw_icon_eye(img, f * 0.29, f * 0.59, f * 0.048, outline)
	_draw_icon_eye(img, f * 0.40, f * 0.59, f * 0.048, outline)
	_draw_icon_eye(img, f * 0.62, f * 0.62, f * 0.044, outline)
	_draw_icon_eye(img, f * 0.72, f * 0.62, f * 0.044, outline)
	_draw_capsule(img, f * 0.24, f * 0.51, f * 0.44, f * 0.53, f * 0.022, outline, outline, 0.0)
	_draw_capsule(img, f * 0.58, f * 0.55, f * 0.76, f * 0.54, f * 0.022, outline, outline, 0.0)


# ------------------------------------------------------------------------------
# Zombie Portraits (All 8 Adventure 1-5 Species)
# ------------------------------------------------------------------------------

static func _draw_zombie_portrait(img: Image, s: int, zombie_id: String) -> void:
	var f: float = float(s)
	var outline: Color = Color(0.10, 0.12, 0.13)
	var skin: Color = Color(0.58, 0.70, 0.53)
	var is_athlete: bool = (zombie_id == "polevaulter_zombie")
	var coat_col: Color = Color(0.84, 0.22, 0.20) if is_athlete else Color(0.36, 0.27, 0.22)

	# Shoulders & coat + red tie.
	_draw_outlined_ellipse(img, f * 0.50, f * 0.90, f * 0.30, f * 0.18, coat_col, outline, f * 0.028)
	if not is_athlete:
		_draw_capsule(img, f * 0.50, f * 0.76, f * 0.49, f * 0.94, f * 0.042, Color(0.86, 0.14, 0.16), outline, f * 0.018)
	else:
		_draw_capsule(img, f * 0.30, f * 0.85, f * 0.70, f * 0.85, f * 0.042, Color(0.95, 0.94, 0.90), outline, 0.0)

	# Special hybrid / armored heads!
	match zombie_id:
		"peashooter_zombie":
			_draw_outlined_ellipse(img, f * 0.54, f * 0.48, f * 0.22, f * 0.20, Color(0.42, 0.84, 0.22), outline, f * 0.03)
			_draw_capsule(img, f * 0.42, f * 0.48, f * 0.20, f * 0.48, f * 0.095, Color(0.42, 0.84, 0.22), outline, f * 0.026)
			_draw_outlined_ellipse(img, f * 0.18, f * 0.48, f * 0.065, f * 0.12, Color(0.24, 0.62, 0.14), outline, f * 0.024)
			_draw_ellipse(img, f * 0.17, f * 0.48, f * 0.035, f * 0.072, Color(0.08, 0.16, 0.06))
			_draw_outlined_ellipse(img, f * 0.47, f * 0.42, f * 0.065, f * 0.072, Color(1.0, 0.94, 0.36), outline, f * 0.02)
			_draw_ellipse(img, f * 0.45, f * 0.42, f * 0.028, f * 0.028, outline)
			return
		"wall_nut_zombie":
			_draw_outlined_ellipse(img, f * 0.50, f * 0.48, f * 0.25, f * 0.28, Color(0.76, 0.52, 0.27), outline, f * 0.03)
			_draw_ellipse(img, f * 0.42, f * 0.38, f * 0.09, f * 0.12, Color(0.94, 0.78, 0.52, 0.58))
			_draw_icon_eye(img, f * 0.41, f * 0.46, f * 0.056, outline)
			_draw_icon_eye(img, f * 0.56, f * 0.46, f * 0.056, outline)
			_draw_capsule(img, f * 0.34, f * 0.37, f * 0.62, f * 0.39, f * 0.024, outline, outline, 0.0)
			return
		"cherry_nut_zombie":
			_draw_capsule(img, f * 0.50, f * 0.24, f * 0.56, f * 0.11, f * 0.03, Color(0.32, 0.78, 0.18), outline, f * 0.018)
			_draw_outlined_ellipse(img, f * 0.64, f * 0.15, f * 0.09, f * 0.045, Color(0.38, 0.86, 0.22), outline, f * 0.018)
			_draw_outlined_ellipse(img, f * 0.50, f * 0.50, f * 0.25, f * 0.27, Color(0.86, 0.16, 0.26), outline, f * 0.03)
			_draw_ellipse(img, f * 0.42, f * 0.40, f * 0.09, f * 0.11, Color(1.0, 0.58, 0.60, 0.58))
			_draw_icon_eye(img, f * 0.41, f * 0.48, f * 0.056, outline)
			_draw_icon_eye(img, f * 0.56, f * 0.48, f * 0.056, outline)
			_draw_capsule(img, f * 0.34, f * 0.39, f * 0.62, f * 0.41, f * 0.024, outline, outline, 0.0)
			return

	# Standard zombie cranium & jaw.
	_draw_outlined_ellipse(img, f * 0.48, f * 0.64, f * 0.17, f * 0.12, Color(0.45, 0.56, 0.40), outline, f * 0.026)
	_draw_outlined_ellipse(img, f * 0.50, f * 0.50, f * 0.22, f * 0.21, skin, outline, f * 0.028)

	# Asymmetrical googly zombie eyes!
	_draw_outlined_ellipse(img, f * 0.40, f * 0.50, f * 0.072, f * 0.076, Color(0.98, 0.97, 0.86), outline, f * 0.02)
	_draw_ellipse(img, f * 0.38, f * 0.50, f * 0.026, f * 0.026, outline)
	_draw_outlined_ellipse(img, f * 0.55, f * 0.51, f * 0.055, f * 0.060, Color(0.98, 0.97, 0.86), outline, f * 0.02)
	_draw_ellipse(img, f * 0.53, f * 0.51, f * 0.022, f * 0.022, outline)
	# Toothy grin.
	_draw_capsule(img, f * 0.41, f * 0.63, f * 0.54, f * 0.63, f * 0.036, Color(0.24, 0.12, 0.14), outline, f * 0.015)

	# Headgear / props.
	match zombie_id:
		"cone_zombie":
			_draw_triangle(img, Vector2(f * 0.28, f * 0.36), Vector2(f * 0.52, f * 0.07), Vector2(f * 0.74, f * 0.36), Color(0.98, 0.46, 0.10), outline, f * 0.026)
			_draw_capsule(img, f * 0.38, f * 0.26, f * 0.64, f * 0.26, f * 0.032, Color(1.0, 0.96, 0.86), Color(1.0, 0.96, 0.86), 0.0)
		"bucket_zombie":
			_draw_box(img, f * 0.30, f * 0.13, f * 0.70, f * 0.42, Color(0.68, 0.74, 0.80), outline, f * 0.028)
			_draw_box(img, f * 0.52, f * 0.16, f * 0.65, f * 0.32, Color(0.84, 0.16, 0.18), Color(0.84, 0.16, 0.18), 0.0)
		"flag_zombie":
			_draw_capsule(img, f * 0.24, f * 0.84, f * 0.24, f * 0.10, f * 0.026, Color(0.58, 0.36, 0.18), outline, f * 0.015)
			_draw_box(img, f * 0.24, f * 0.10, f * 0.54, f * 0.29, Color(0.88, 0.14, 0.18), outline, f * 0.02)
			_draw_ellipse(img, f * 0.39, f * 0.195, f * 0.062, f * 0.048, Color(0.98, 0.82, 0.86))
		"polevaulter_zombie":
			_draw_capsule(img, f * 0.29, f * 0.38, f * 0.71, f * 0.38, f * 0.040, Color(0.92, 0.16, 0.16), outline, f * 0.018)
			_draw_capsule(img, f * 0.12, f * 0.78, f * 0.88, f * 0.64, f * 0.032, Color(0.88, 0.90, 0.94), outline, f * 0.018)


# ------------------------------------------------------------------------------
# Fast Anti-Aliased Software Raster Primitives on Image
# ------------------------------------------------------------------------------

static func _blend_pixel(img: Image, x: int, y: int, src: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height() or src.a <= 0.004:
		return
	var dst: Color = img.get_pixel(x, y)
	var out_a: float = src.a + dst.a * (1.0 - src.a)
	if out_a <= 0.004:
		return
	var inv_a: float = 1.0 / out_a
	var out_r: float = (src.r * src.a + dst.r * dst.a * (1.0 - src.a)) * inv_a
	var out_g: float = (src.g * src.a + dst.g * dst.a * (1.0 - src.a)) * inv_a
	var out_b: float = (src.b * src.a + dst.b * dst.a * (1.0 - src.a)) * inv_a
	img.set_pixel(x, y, Color(out_r, out_g, out_b, out_a))


static func _draw_ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, col: Color) -> void:
	if rx <= 0.5 or ry <= 0.5:
		return
	var x0: int = maxi(int(floorf(cx - rx - 1.5)), 0)
	var x1: int = mini(int(ceilf(cx + rx + 1.5)), img.get_width() - 1)
	var y0: int = maxi(int(floorf(cy - ry - 1.5)), 0)
	var y1: int = mini(int(ceilf(cy + ry + 1.5)), img.get_height() - 1)
	var min_r: float = minf(rx, ry)
	for y: int in range(y0, y1 + 1):
		var dy: float = (float(y) + 0.5 - cy) / ry
		for x: int in range(x0, x1 + 1):
			var dx: float = (float(x) + 0.5 - cx) / rx
			var d: float = sqrt(dx * dx + dy * dy)
			var cov: float = clampf((1.0 - d) * min_r + 0.5, 0.0, 1.0)
			if cov > 0.01:
				_blend_pixel(img, x, y, Color(col.r, col.g, col.b, col.a * cov))


static func _draw_outlined_ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, fill: Color, outline: Color, border: float) -> void:
	if border > 0.25:
		_draw_ellipse(img, cx, cy, rx + border, ry + border, outline)
	_draw_ellipse(img, cx, cy, rx, ry, fill)


static func _draw_capsule(
	img: Image,
	x0_f: float,
	y0_f: float,
	x1_f: float,
	y1_f: float,
	radius: float,
	fill: Color,
	outline: Color,
	border: float
) -> void:
	var outer_r: float = radius + border
	var min_x: int = maxi(int(floorf(minf(x0_f, x1_f) - outer_r - 1.5)), 0)
	var max_x: int = mini(int(ceilf(maxf(x0_f, x1_f) + outer_r + 1.5)), img.get_width() - 1)
	var min_y: int = maxi(int(floorf(minf(y0_f, y1_f) - outer_r - 1.5)), 0)
	var max_y: int = mini(int(ceilf(maxf(y0_f, y1_f) + outer_r + 1.5)), img.get_height() - 1)
	var ab: Vector2 = Vector2(x1_f - x0_f, y1_f - y0_f)
	var ab_len_sq: float = maxf(ab.length_squared(), 0.0001)
	for y: int in range(min_y, max_y + 1):
		for x: int in range(min_x, max_x + 1):
			var p: Vector2 = Vector2(float(x) + 0.5 - x0_f, float(y) + 0.5 - y0_f)
			var t: float = clampf(p.dot(ab) / ab_len_sq, 0.0, 1.0)
			var dist: float = (p - ab * t).length()
			if dist <= outer_r + 0.7:
				if border > 0.25 and dist > radius - 0.5:
					var cov_o: float = clampf(outer_r - dist + 0.5, 0.0, 1.0)
					_blend_pixel(img, x, y, Color(outline.r, outline.g, outline.b, outline.a * cov_o))
				if dist <= radius + 0.5:
					var cov_f: float = clampf(radius - dist + 0.5, 0.0, 1.0)
					_blend_pixel(img, x, y, Color(fill.r, fill.g, fill.b, fill.a * cov_f))


static func _draw_box(img: Image, x0_f: float, y0_f: float, x1_f: float, y1_f: float, fill: Color, outline: Color, border: float) -> void:
	var min_x: int = maxi(int(floorf(x0_f - border)), 0)
	var max_x: int = mini(int(ceilf(x1_f + border)), img.get_width() - 1)
	var min_y: int = maxi(int(floorf(y0_f - border)), 0)
	var max_y: int = mini(int(ceilf(y1_f + border)), img.get_height() - 1)
	for y: int in range(min_y, max_y + 1):
		for x: int in range(min_x, max_x + 1):
			var fx: float = float(x) + 0.5
			var fy: float = float(y) + 0.5
			if fx >= x0_f and fx <= x1_f and fy >= y0_f and fy <= y1_f:
				_blend_pixel(img, x, y, fill)
			elif border > 0.25:
				_blend_pixel(img, x, y, outline)


static func _draw_triangle(img: Image, a: Vector2, b: Vector2, c: Vector2, fill: Color, outline: Color, border: float) -> void:
	var min_x: int = maxi(int(floorf(minf(minf(a.x, b.x), c.x) - border - 1.0)), 0)
	var max_x: int = mini(int(ceilf(maxf(maxf(a.x, b.x), c.x) + border + 1.0)), img.get_width() - 1)
	var min_y: int = maxi(int(floorf(minf(minf(a.y, b.y), c.y) - border - 1.0)), 0)
	var max_y: int = mini(int(ceilf(maxf(maxf(a.y, b.y), c.y) + border + 1.0)), img.get_height() - 1)
	for y: int in range(min_y, max_y + 1):
		for x: int in range(min_x, max_x + 1):
			var p: Vector2 = Vector2(float(x) + 0.5, float(y) + 0.5)
			if _point_in_triangle(p, a, b, c):
				_blend_pixel(img, x, y, fill)
	if border > 0.25:
		_draw_capsule(img, a.x, a.y, b.x, b.y, border * 0.55, outline, outline, 0.0)
		_draw_capsule(img, b.x, b.y, c.x, c.y, border * 0.55, outline, outline, 0.0)
		_draw_capsule(img, c.x, c.y, a.x, a.y, border * 0.55, outline, outline, 0.0)


static func _point_in_triangle(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var d1: float = (p.x - b.x) * (a.y - b.y) - (a.x - b.x) * (p.y - b.y)
	var d2: float = (p.x - c.x) * (b.y - c.y) - (b.x - c.x) * (p.y - c.y)
	var d3: float = (p.x - a.x) * (c.y - a.y) - (c.x - a.x) * (p.y - a.y)
	var has_neg: bool = (d1 < 0.0) or (d2 < 0.0) or (d3 < 0.0)
	var has_pos: bool = (d1 > 0.0) or (d2 > 0.0) or (d3 > 0.0)
	return not (has_neg and has_pos)


static func _draw_petal_ring(img: Image, cx: float, cy: float, radius: float, count: int, col_a: Color, col_b: Color, outline: Color) -> void:
	for i: int in range(count):
		var ang: float = TAU * float(i) / float(count)
		var px: float = cx + cos(ang) * radius * 0.78
		var py: float = cy + sin(ang) * radius * 0.78
		var col: Color = col_a if (i % 2 == 0) else col_b
		_draw_outlined_ellipse(img, px, py, radius * 0.26, radius * 0.26, col, outline, radius * 0.065)


static func _draw_icon_eye(img: Image, cx: float, cy: float, r: float, outline: Color) -> void:
	_draw_outlined_ellipse(img, cx, cy, r, r * 1.12, Color.WHITE, outline, maxf(r * 0.28, 1.2))
	_draw_ellipse(img, cx + r * 0.24, cy, r * 0.46, r * 0.50, Color(0.08, 0.08, 0.10))
	_draw_ellipse(img, cx + r * 0.08, cy - r * 0.25, r * 0.22, r * 0.22, Color.WHITE)


static func _draw_sparkle_star(img: Image, cx: float, cy: float, r: float, col: Color) -> void:
	_draw_capsule(img, cx - r, cy, cx + r, cy, r * 0.20, col, Color(0.42, 0.22, 0.02), r * 0.10)
	_draw_capsule(img, cx, cy - r, cx, cy + r, r * 0.20, col, Color(0.42, 0.22, 0.02), r * 0.10)
	_draw_ellipse(img, cx, cy, r * 0.32, r * 0.32, Color.WHITE)


static func _draw_smile_curve(img: Image, cx: float, cy: float, half_w: float, depth: float, col: Color, thickness: float) -> void:
	_draw_capsule(img, cx - half_w, cy - depth * 0.3, cx - half_w * 0.35, cy + depth * 0.65, thickness, col, col, 0.0)
	_draw_capsule(img, cx - half_w * 0.35, cy + depth * 0.65, cx + half_w * 0.35, cy + depth * 0.65, thickness, col, col, 0.0)
	_draw_capsule(img, cx + half_w * 0.35, cy + depth * 0.65, cx + half_w, cy - depth * 0.3, thickness, col, col, 0.0)


# ------------------------------------------------------------------------------
# UI HUD Icons (Sun Medallion, Plant Food Leaf, Shovel, Zombie Head, Flag)
# ------------------------------------------------------------------------------

static func _draw_ui_icon(img: Image, f: float, icon_id: String) -> void:
	var outline: Color = Color(0.16, 0.10, 0.04, 1.0)
	match icon_id:
		"sun_orb", "sun":
			_draw_petal_ring(img, f * 0.50, f * 0.50, f * 0.44, 12, Color(1.0, 0.68, 0.06), Color(1.0, 0.90, 0.22), Color(0.54, 0.28, 0.02))
			_draw_outlined_ellipse(img, f * 0.50, f * 0.50, f * 0.28, f * 0.28, Color(1.0, 0.86, 0.16), Color(0.62, 0.34, 0.02), f * 0.025)
			_draw_ellipse(img, f * 0.44, f * 0.43, f * 0.14, f * 0.12, Color(1.0, 1.0, 0.86, 0.90))
		"plant_food", "leaf":
			_draw_ellipse(img, f * 0.50, f * 0.50, f * 0.44, f * 0.44, Color(0.18, 1.0, 0.38, 0.30))
			_draw_outlined_ellipse(img, f * 0.52, f * 0.48, f * 0.30, f * 0.24, Color(0.22, 0.94, 0.34), Color(0.06, 0.28, 0.10), f * 0.036)
			_draw_capsule(img, f * 0.24, f * 0.78, f * 0.74, f * 0.26, f * 0.042, Color(0.86, 1.0, 0.72), Color(0.06, 0.28, 0.10), f * 0.018)
			_draw_sparkle_star(img, f * 0.78, f * 0.22, f * 0.10, Color(0.88, 1.0, 0.62))
		"shovel":
			_draw_capsule(img, f * 0.24, f * 0.78, f * 0.58, f * 0.44, f * 0.055, Color(0.68, 0.44, 0.20), outline, f * 0.026)
			_draw_outlined_ellipse(img, f * 0.20, f * 0.82, f * 0.11, f * 0.08, Color(0.86, 0.20, 0.16), outline, f * 0.024)
			_draw_triangle(img, Vector2(f * 0.52, f * 0.30), Vector2(f * 0.86, f * 0.16), Vector2(f * 0.72, f * 0.50), Color(0.76, 0.82, 0.88), outline, f * 0.030)
		"zombie_head":
			var z_out: Color = Color(0.10, 0.12, 0.13)
			_draw_outlined_ellipse(img, f * 0.48, f * 0.68, f * 0.26, f * 0.18, Color(0.45, 0.56, 0.40), z_out, f * 0.032)
			_draw_outlined_ellipse(img, f * 0.50, f * 0.46, f * 0.32, f * 0.31, Color(0.58, 0.70, 0.53), z_out, f * 0.036)
			_draw_outlined_ellipse(img, f * 0.36, f * 0.46, f * 0.105, f * 0.11, Color(0.98, 0.97, 0.86), z_out, f * 0.024)
			_draw_ellipse(img, f * 0.34, f * 0.46, f * 0.04, f * 0.04, z_out)
			_draw_outlined_ellipse(img, f * 0.58, f * 0.48, f * 0.082, f * 0.088, Color(0.98, 0.97, 0.86), z_out, f * 0.024)
			_draw_ellipse(img, f * 0.56, f * 0.48, f * 0.034, f * 0.034, z_out)
			_draw_capsule(img, f * 0.38, f * 0.66, f * 0.58, f * 0.66, f * 0.052, Color(0.24, 0.12, 0.14), z_out, f * 0.020)
		"flag":
			_draw_capsule(img, f * 0.28, f * 0.88, f * 0.28, f * 0.14, f * 0.036, Color(0.58, 0.36, 0.18), outline, f * 0.020)
			_draw_box(img, f * 0.28, f * 0.16, f * 0.80, f * 0.52, Color(0.88, 0.14, 0.18), outline, f * 0.026)
			_draw_ellipse(img, f * 0.54, f * 0.34, f * 0.11, f * 0.09, Color(0.98, 0.84, 0.86))
		_:
			_draw_sparkle_star(img, f * 0.50, f * 0.50, f * 0.34, Color(1.0, 0.88, 0.24))
