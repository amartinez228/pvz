class_name UiTheme
extends RefCounted

## Shared PvZ2-styled visual theme helpers, StyleBoxFlat builders, and cached
## procedural UI icons + safe ProceduralIconFactory adapter.
## Strictly decoupled from gameplay world nodes (no LawnGrid/LaneSimulator refs).

const ICON_FACTORY_PATH: String = "res://scripts/visuals/procedural_icon_factory.gd"

# Warm PvZ2 wooden / parchment / sunlit emerald palette
const WOOD_DARK: Color = Color(0.24, 0.13, 0.06, 0.97)
const WOOD_MID: Color = Color(0.41, 0.23, 0.11, 0.97)
const WOOD_LIGHT: Color = Color(0.56, 0.34, 0.17, 0.98)
const GOLD_TRIM: Color = Color(0.89, 0.70, 0.27, 1.0)
const GOLD_BRIGHT: Color = Color(1.0, 0.87, 0.32, 1.0)
const PARCHMENT_BG: Color = Color(0.95, 0.90, 0.77, 1.0)
const PARCHMENT_CARD: Color = Color(0.98, 0.95, 0.86, 1.0)
const PARCHMENT_DARK: Color = Color(0.85, 0.78, 0.62, 1.0)
const INK_DARK: Color = Color(0.18, 0.11, 0.05, 1.0)
const INK_MUTED: Color = Color(0.39, 0.29, 0.18, 1.0)
const EMERALD_MAIN: Color = Color(0.18, 0.62, 0.25, 1.0)
const EMERALD_HOVER: Color = Color(0.24, 0.73, 0.31, 1.0)
const EMERALD_DARK: Color = Color(0.11, 0.42, 0.17, 1.0)
const AMBER_MAIN: Color = Color(0.86, 0.54, 0.10, 1.0)
const AMBER_HOVER: Color = Color(0.96, 0.64, 0.16, 1.0)
const CRIMSON_MAIN: Color = Color(0.74, 0.18, 0.16, 1.0)
const CRIMSON_HOVER: Color = Color(0.86, 0.25, 0.22, 1.0)
const HYBRID_PURPLE: Color = Color(0.56, 0.24, 0.74, 1.0)
const HYBRID_GOLD: Color = Color(0.94, 0.69, 0.15, 1.0)

static var _ui_icon_cache: Dictionary = {}
static var _fallback_icon_cache: Dictionary = {}
static var _display_font_ref: WeakRef = null
static var _banner_font_ref: WeakRef = null
static var _ui_icon_factory_checked: bool = false
static var _ui_icon_factory_has_method: bool = false
static var _ui_icon_factory_arg_count: int = 0


static func get_display_font() -> Font:
	if _display_font_ref != null:
		var cached: Variant = _display_font_ref.get_ref()
		if cached is Font:
			return cached as Font
	var fv: FontVariation = FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.variation_embolden = 0.44
	fv.spacing_glyph = 0
	_display_font_ref = weakref(fv)
	return fv


static func get_banner_font() -> Font:
	if _banner_font_ref != null:
		var cached: Variant = _banner_font_ref.get_ref()
		if cached is Font:
			return cached as Font
	var fv: FontVariation = FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.variation_embolden = 0.62
	fv.spacing_glyph = 1
	_banner_font_ref = weakref(fv)
	return fv


static func load_ui_texture(texture_name: String) -> Texture2D:
	var path: String = "res://assets/art/ui/%s.png" % texture_name
	if ResourceLoader.exists(path):
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is Texture2D:
			var tex: Texture2D = loaded as Texture2D
			if tex.get_width() > 0 and tex.get_height() > 0:
				return tex
	return null


static func make_texture_stylebox(
	tex: Texture2D,
	modulate: Color = Color.WHITE,
	pad_h: int = 0,
	pad_v: int = 0
) -> StyleBoxTexture:
	var sb: StyleBoxTexture = StyleBoxTexture.new()
	sb.texture = tex
	sb.modulate_color = modulate
	sb.content_margin_left = float(pad_h)
	sb.content_margin_right = float(pad_h)
	sb.content_margin_top = float(pad_v)
	sb.content_margin_bottom = float(pad_v)
	return sb


static func make_empty_stylebox(pad_h: int = 0, pad_v: int = 0) -> StyleBoxEmpty:
	var sb: StyleBoxEmpty = StyleBoxEmpty.new()
	sb.content_margin_left = float(pad_h)
	sb.content_margin_right = float(pad_h)
	sb.content_margin_top = float(pad_v)
	sb.content_margin_bottom = float(pad_v)
	return sb


static func style_textured_button(
	button: Button,
	tex: Texture2D,
	normal_modulate: Color = Color.WHITE,
	hover_modulate: Color = Color(1.12, 1.12, 1.08, 1.0),
	pressed_modulate: Color = Color(0.84, 0.84, 0.84, 1.0),
	disabled_modulate: Color = Color(0.55, 0.55, 0.55, 0.72)
) -> void:
	if button == null or tex == null:
		return
	var normal_sb: StyleBoxTexture = make_texture_stylebox(tex, normal_modulate, 0, 0)
	var hover_sb: StyleBoxTexture = make_texture_stylebox(tex, hover_modulate, 0, 0)
	var pressed_sb: StyleBoxTexture = make_texture_stylebox(tex, pressed_modulate, 0, 0)
	var disabled_sb: StyleBoxTexture = make_texture_stylebox(tex, disabled_modulate, 0, 0)
	button.add_theme_stylebox_override(&"normal", normal_sb)
	button.add_theme_stylebox_override(&"hover", hover_sb)
	button.add_theme_stylebox_override(&"pressed", pressed_sb)
	button.add_theme_stylebox_override(&"focus", make_empty_stylebox())
	button.add_theme_stylebox_override(&"disabled", disabled_sb)


static func _get_weak_cached_texture(cache: Dictionary, key: String) -> Texture2D:
	if not cache.has(key):
		return null
	var ref_raw: Variant = cache.get(key, null)
	if ref_raw is WeakRef:
		var target: Variant = (ref_raw as WeakRef).get_ref()
		if target is Texture2D:
			return target as Texture2D
	cache.erase(key)
	return null


static func clear_icon_caches() -> void:
	_ui_icon_cache.clear()
	_fallback_icon_cache.clear()
	_display_font_ref = null
	_banner_font_ref = null
	_ui_icon_factory_checked = false
	_ui_icon_factory_has_method = false
	_ui_icon_factory_arg_count = 0


## Atomically writes text/JSON to target_path via a sibling .tmp file and rename.
## Prevents corrupted save files if the app is killed mid-write on iOS or Windows.
static func write_text_atomic(target_path: String, content: String) -> Error:
	var tmp_path: String = target_path + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(content)
	file.flush()
	file.close()

	var tmp_abs: String = ProjectSettings.globalize_path(tmp_path)
	var dst_abs: String = ProjectSettings.globalize_path(target_path)
	var err: Error = DirAccess.rename_absolute(tmp_abs, dst_abs)
	if err != OK and FileAccess.file_exists(target_path):
		var bak_abs: String = dst_abs + ".bak"
		if FileAccess.file_exists(bak_abs):
			DirAccess.remove_absolute(bak_abs)
		var bak_err: Error = DirAccess.rename_absolute(dst_abs, bak_abs)
		if bak_err == OK:
			err = DirAccess.rename_absolute(tmp_abs, dst_abs)
			if err == OK:
				DirAccess.remove_absolute(bak_abs)
			else:
				DirAccess.rename_absolute(bak_abs, dst_abs)
				DirAccess.remove_absolute(tmp_abs)
		else:
			DirAccess.remove_absolute(tmp_abs)
	elif err != OK:
		DirAccess.remove_absolute(tmp_abs)
	return err


# ------------------------------------------------------------------------------
# Safe Autoload Bridges (compatible with both runtime and --script preload())
# ------------------------------------------------------------------------------

static func get_event_bus(node: Node) -> Node:
	if node == null or not node.is_inside_tree():
		return null
	return node.get_node_or_null("/root/EventBus")


static func get_fusion_registry(node: Node) -> Node:
	if node == null or not node.is_inside_tree():
		return null
	return node.get_node_or_null("/root/FusionRegistry")


static func emit_bus0(node: Node, sig: StringName) -> void:
	var bus: Node = get_event_bus(node)
	if bus != null and bus.has_signal(sig):
		bus.emit_signal(sig)


static func emit_bus1(node: Node, sig: StringName, a0: Variant) -> void:
	var bus: Node = get_event_bus(node)
	if bus != null and bus.has_signal(sig):
		bus.emit_signal(sig, a0)


static func emit_bus2(node: Node, sig: StringName, a0: Variant, a1: Variant) -> void:
	var bus: Node = get_event_bus(node)
	if bus != null and bus.has_signal(sig):
		bus.emit_signal(sig, a0, a1)


static func emit_bus3(node: Node, sig: StringName, a0: Variant, a1: Variant, a2: Variant) -> void:
	var bus: Node = get_event_bus(node)
	if bus != null and bus.has_signal(sig):
		bus.emit_signal(sig, a0, a1, a2)


static func emit_bus4(node: Node, sig: StringName, a0: Variant, a1: Variant, a2: Variant, a3: Variant) -> void:
	var bus: Node = get_event_bus(node)
	if bus != null and bus.has_signal(sig):
		bus.emit_signal(sig, a0, a1, a2, a3)


static func reg_has_plant(node: Node, plant_id: String) -> bool:
	var reg: Node = get_fusion_registry(node)
	if reg == null:
		return false
	var raw: Variant = reg.call(&"has_plant", plant_id)
	return raw is bool and (raw as bool)


static func reg_get_plant(node: Node, plant_id: String) -> PlantData:
	var reg: Node = get_fusion_registry(node)
	if reg == null:
		return null
	var raw: Variant = reg.call(&"get_plant", plant_id)
	if raw is PlantData:
		return raw as PlantData
	return null


static func reg_get_all_plants(node: Node) -> Array[PlantData]:
	return _extract_plant_array(get_fusion_registry(node), &"get_all_plants")


static func reg_get_base_plants(node: Node) -> Array[PlantData]:
	return _extract_plant_array(get_fusion_registry(node), &"get_base_plants")


static func reg_get_hybrid_plants(node: Node) -> Array[PlantData]:
	return _extract_plant_array(get_fusion_registry(node), &"get_hybrid_plants")


static func reg_get_projectile(node: Node, projectile_id: String) -> ProjectileData:
	var reg: Node = get_fusion_registry(node)
	if reg == null:
		return null
	var raw: Variant = reg.call(&"get_projectile", projectile_id)
	if raw is ProjectileData:
		return raw as ProjectileData
	return null


static func reg_get_zombie(node: Node, zombie_id: String) -> ZombieData:
	var reg: Node = get_fusion_registry(node)
	if reg == null:
		return null
	var raw: Variant = reg.call(&"get_zombie", zombie_id)
	if raw is ZombieData:
		return raw as ZombieData
	return null


static func reg_get_all_zombies(node: Node) -> Array[ZombieData]:
	var out: Array[ZombieData] = []
	var reg: Node = get_fusion_registry(node)
	if reg == null:
		return out
	var raw: Variant = reg.call(&"get_all_zombies")
	if raw is Array:
		var arr: Array = raw as Array
		for i: int in range(arr.size()):
			var item: Variant = arr[i]
			if item is ZombieData:
				out.append(item as ZombieData)
	return out


static func reg_get_level(node: Node, level_number: int) -> LevelData:
	var reg: Node = get_fusion_registry(node)
	if reg == null:
		return null
	var raw: Variant = reg.call(&"get_level", level_number)
	if raw is LevelData:
		return raw as LevelData
	return null


static func reg_get_all_levels(node: Node) -> Array[LevelData]:
	var out: Array[LevelData] = []
	var reg: Node = get_fusion_registry(node)
	if reg == null:
		return out
	var raw: Variant = reg.call(&"get_all_levels")
	if raw is Array:
		var arr: Array = raw as Array
		for i: int in range(arr.size()):
			var item: Variant = arr[i]
			if item is LevelData:
				out.append(item as LevelData)
	return out


static func reg_get_recipe_by_id(node: Node, recipe_id: String) -> FusionRecipe:
	var reg: Node = get_fusion_registry(node)
	if reg == null:
		return null
	var raw: Variant = reg.call(&"get_recipe_by_id", recipe_id)
	if raw is FusionRecipe:
		return raw as FusionRecipe
	return null


static func reg_get_all_recipes(node: Node) -> Array[FusionRecipe]:
	var out: Array[FusionRecipe] = []
	var reg: Node = get_fusion_registry(node)
	if reg == null:
		return out
	var raw: Variant = reg.call(&"get_all_recipes")
	if raw is Array:
		var arr: Array = raw as Array
		for i: int in range(arr.size()):
			var item: Variant = arr[i]
			if item is FusionRecipe:
				out.append(item as FusionRecipe)
	return out


static func reg_get_recipes_for_plant(node: Node, plant_id: String) -> Array[FusionRecipe]:
	var out: Array[FusionRecipe] = []
	var reg: Node = get_fusion_registry(node)
	if reg == null:
		return out
	var raw: Variant = reg.call(&"get_recipes_for_plant", plant_id)
	if raw is Array:
		var arr: Array = raw as Array
		for i: int in range(arr.size()):
			var item: Variant = arr[i]
			if item is FusionRecipe:
				out.append(item as FusionRecipe)
	return out


static func reg_get_recipes_producing(node: Node, result_plant_id: String) -> Array[FusionRecipe]:
	var out: Array[FusionRecipe] = []
	var reg: Node = get_fusion_registry(node)
	if reg == null:
		return out
	var raw: Variant = reg.call(&"get_recipes_producing", result_plant_id)
	if raw is Array:
		var arr: Array = raw as Array
		for i: int in range(arr.size()):
			var item: Variant = arr[i]
			if item is FusionRecipe:
				out.append(item as FusionRecipe)
	return out


static func reg_is_fusion_discovered(node: Node, recipe_id: String) -> bool:
	var reg: Node = get_fusion_registry(node)
	if reg == null:
		return false
	var raw: Variant = reg.call(&"is_fusion_discovered", recipe_id)
	return raw is bool and (raw as bool)


static func reg_get_discovered_fusion_ids(node: Node) -> Array[String]:
	var out: Array[String] = []
	var reg: Node = get_fusion_registry(node)
	if reg == null:
		return out
	var raw: Variant = reg.call(&"get_discovered_fusion_ids")
	if raw is Array:
		var arr: Array = raw as Array
		for i: int in range(arr.size()):
			var item: Variant = arr[i]
			if item is String:
				out.append(item as String)
	return out


static func reg_get_almanac_completion_ratio(node: Node) -> float:
	var reg: Node = get_fusion_registry(node)
	if reg == null:
		return 0.0
	var raw: Variant = reg.call(&"get_almanac_completion_ratio")
	if raw is float:
		return raw as float
	if raw is int:
		return float(raw as int)
	return 0.0


static func reg_serialize_almanac_state(node: Node) -> Dictionary:
	var reg: Node = get_fusion_registry(node)
	if reg == null:
		return {}
	var raw: Variant = reg.call(&"serialize_almanac_state")
	if raw is Dictionary:
		return raw as Dictionary
	return {}


static func reg_deserialize_almanac_state(node: Node, state: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var reg: Node = get_fusion_registry(node)
	if reg == null:
		out.append("FusionRegistry unavailable.")
		return out
	var raw: Variant = reg.call(&"deserialize_almanac_state", state)
	if raw is Array:
		var arr: Array = raw as Array
		for i: int in range(arr.size()):
			var item: Variant = arr[i]
			if item is String:
				out.append(item as String)
	return out


static func _extract_plant_array(reg: Node, method_name: StringName) -> Array[PlantData]:
	var out: Array[PlantData] = []
	if reg == null:
		return out
	var raw: Variant = reg.call(method_name)
	if raw is Array:
		var arr: Array = raw as Array
		for i: int in range(arr.size()):
			var item: Variant = arr[i]
			if item is PlantData:
				out.append(item as PlantData)
	return out


static func make_panel_style(
	bg_color: Color,
	border_color: Color,
	border_width: int = 3,
	corner_radius: int = 12,
	shadow_size: int = 4,
	padding_h: int = 10,
	padding_v: int = 8
) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = border_color
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	style.corner_radius_top_left = corner_radius
	style.corner_radius_top_right = corner_radius
	style.corner_radius_bottom_left = corner_radius
	style.corner_radius_bottom_right = corner_radius
	if shadow_size > 0:
		style.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
		style.shadow_size = shadow_size
		style.shadow_offset = Vector2(0.0, 3.0)
	style.content_margin_left = float(padding_h)
	style.content_margin_right = float(padding_h)
	style.content_margin_top = float(padding_v)
	style.content_margin_bottom = float(padding_v)
	return style


static func style_button(
	button: Button,
	base_color: Color,
	border_color: Color = GOLD_TRIM,
	text_color: Color = Color.WHITE,
	corner_radius: int = 12,
	font_size: int = 20
) -> void:
	if button == null:
		return
	var normal_style: StyleBoxFlat = make_panel_style(base_color, border_color, 3, corner_radius, 4, 12, 8)
	var hover_style: StyleBoxFlat = make_panel_style(base_color.lightened(0.12), border_color.lightened(0.12), 3, corner_radius, 5, 12, 8)
	var pressed_style: StyleBoxFlat = make_panel_style(base_color.darkened(0.16), border_color, 3, corner_radius, 1, 12, 8)
	var disabled_style: StyleBoxFlat = make_panel_style(base_color.darkened(0.45), border_color.darkened(0.4), 2, corner_radius, 0, 12, 8)

	button.add_theme_stylebox_override(&"normal", normal_style)
	button.add_theme_stylebox_override(&"hover", hover_style)
	button.add_theme_stylebox_override(&"pressed", pressed_style)
	button.add_theme_stylebox_override(&"focus", hover_style)
	button.add_theme_stylebox_override(&"disabled", disabled_style)
	button.add_theme_color_override(&"font_color", text_color)
	button.add_theme_color_override(&"font_hover_color", text_color)
	button.add_theme_color_override(&"font_pressed_color", text_color)
	button.add_theme_color_override(&"font_focus_color", text_color)
	button.add_theme_color_override(&"font_disabled_color", Color(0.75, 0.75, 0.75, 0.75))
	button.add_theme_color_override(&"font_outline_color", Color(0.08, 0.04, 0.02, 0.88))
	button.add_theme_constant_override(&"outline_size", 4)
	button.add_theme_font_override(&"font", get_display_font())
	button.add_theme_font_size_override(&"font_size", font_size)


static func style_label(
	label: Label,
	font_size: int,
	color: Color,
	outline_size: int = 0,
	outline_color: Color = Color(0.08, 0.04, 0.02, 0.90),
	use_banner_font: bool = false
) -> void:
	if label == null:
		return
	label.add_theme_font_override(&"font", get_banner_font() if use_banner_font else get_display_font())
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	if outline_size > 0:
		label.add_theme_constant_override(&"outline_size", outline_size)
		label.add_theme_color_override(&"font_outline_color", outline_color)
		label.add_theme_color_override(&"font_shadow_color", Color(0.05, 0.02, 0.01, 0.64))
		label.add_theme_constant_override(&"shadow_offset_x", 0)
		label.add_theme_constant_override(&"shadow_offset_y", maxi(2, int(roundf(float(outline_size) * 0.48))))
		label.add_theme_constant_override(&"shadow_outline_size", maxi(2, outline_size))
	else:
		label.add_theme_constant_override(&"outline_size", 0)
		label.add_theme_constant_override(&"shadow_offset_x", 0)
		label.add_theme_constant_override(&"shadow_offset_y", 0)
		label.add_theme_constant_override(&"shadow_outline_size", 0)


static func format_identifier(raw_id: String) -> String:
	if raw_id.is_empty():
		return ""
	var parts: PackedStringArray = raw_id.split("_", false)
	var formatted: PackedStringArray = PackedStringArray()
	for i: int in range(parts.size()):
		var part: String = parts[i]
		if part.is_empty():
			continue
		formatted.append(part.capitalize())
	return " ".join(formatted)


static func get_plant_icon(plant_id: String, size: int = 96) -> Texture2D:
	var tex: Texture2D = ProceduralIconFactory.get_plant_icon(plant_id, size)
	if tex != null:
		return tex
	return _get_fallback_entity_icon("plant", plant_id, size)


static func get_zombie_icon(zombie_id: String, size: int = 96) -> Texture2D:
	var tex: Texture2D = ProceduralIconFactory.get_zombie_icon(zombie_id, size)
	if tex != null:
		return tex
	return _get_fallback_entity_icon("zombie", zombie_id, size)


## Loads a painted PvZ2 UI prop icon from ProceduralIconFactory.get_ui_icon() when
## available, gracefully falling back to crisp WeakRef-cached procedural UI art.
static func get_ui_icon(icon_id: String, size: int = 64) -> Texture2D:
	var factory_tex: Texture2D = _try_get_factory_ui_icon(icon_id, size)
	if factory_tex != null:
		return factory_tex
	match icon_id:
		"sun_orb":
			return get_sun_icon(size)
		"shovel":
			return get_shovel_icon(size)
		"plant_food", "plant_food_leaf":
			return get_plant_food_icon(size, true)
		"zombie_head":
			return get_zombie_head_icon(size)
		"flag":
			return get_flag_icon(size, false)
		_:
			return get_sun_icon(size)


static func _try_get_factory_ui_icon(icon_id: String, size: int) -> Texture2D:
	if not ResourceLoader.exists(ICON_FACTORY_PATH):
		return null
	var loaded: Resource = ResourceLoader.load(ICON_FACTORY_PATH)
	if not (loaded is Script):
		return null
	var scr: Script = loaded as Script
	if not _ui_icon_factory_checked:
		_ui_icon_factory_checked = true
		_ui_icon_factory_has_method = false
		var methods: Array[Dictionary] = scr.get_script_method_list()
		for i: int in range(methods.size()):
			var entry: Dictionary = methods[i]
			var name_raw: Variant = entry.get("name", "")
			if name_raw is String and (name_raw as String) == "get_ui_icon":
				_ui_icon_factory_has_method = true
				var args_raw: Variant = entry.get("args", [])
				if args_raw is Array:
					_ui_icon_factory_arg_count = (args_raw as Array).size()
				else:
					_ui_icon_factory_arg_count = 1
				break
	if not _ui_icon_factory_has_method:
		return null
	var raw: Variant = null
	if _ui_icon_factory_arg_count >= 2:
		raw = scr.call(&"get_ui_icon", icon_id, size)
	else:
		raw = scr.call(&"get_ui_icon", icon_id)
	if raw is Texture2D:
		return raw as Texture2D
	return null


static func _get_fallback_entity_icon(category: String, entity_id: String, size: int) -> Texture2D:
	var safe_size: int = clampi(size, 24, 256)
	var key: String = "%s|%s|%d" % [category, entity_id, safe_size]
	var cached: Texture2D = _get_weak_cached_texture(_fallback_icon_cache, key)
	if cached != null:
		return cached

	var primary: Color = _entity_accent_color(category, entity_id)
	var rim: Color = primary.darkened(0.45)
	var highlight: Color = primary.lightened(0.32)
	var img: Image = Image.create(safe_size, safe_size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var center: Vector2 = Vector2(float(safe_size) * 0.5, float(safe_size) * 0.5)
	var outer_r: float = float(safe_size) * 0.44
	var inner_r: float = float(safe_size) * 0.36
	var hi_center: Vector2 = center + Vector2(-outer_r * 0.25, -outer_r * 0.25)

	for y: int in range(safe_size):
		for x: int in range(safe_size):
			var p: Vector2 = Vector2(float(x) + 0.5, float(y) + 0.5)
			var d: float = p.distance_to(center)
			if d <= outer_r:
				var col: Color = rim
				if d <= inner_r:
					var hd: float = p.distance_to(hi_center) / maxf(1.0, outer_r)
					col = highlight.lerp(primary, clampf(hd, 0.0, 1.0))
				# Soft anti-aliased edge
				var alpha: float = clampf(outer_r - d + 0.5, 0.0, 1.0)
				col.a = alpha
				img.set_pixel(x, y, col)

	# Add a simple recognizable inner emblem (eyes / leaf / zombie brow)
	var eye_y: int = int(roundf(center.y - float(safe_size) * 0.05))
	var eye_dx: int = maxi(3, int(roundf(float(safe_size) * 0.13)))
	var eye_r: float = maxf(2.0, float(safe_size) * 0.065)
	_draw_circle(img, Vector2(center.x - float(eye_dx), float(eye_y)), eye_r, Color.WHITE)
	_draw_circle(img, Vector2(center.x + float(eye_dx), float(eye_y)), eye_r, Color.WHITE)
	_draw_circle(img, Vector2(center.x - float(eye_dx) + 1.0, float(eye_y)), eye_r * 0.5, Color(0.1, 0.08, 0.08, 1.0))
	_draw_circle(img, Vector2(center.x + float(eye_dx) + 1.0, float(eye_y)), eye_r * 0.5, Color(0.1, 0.08, 0.08, 1.0))

	if category == "plant":
		_draw_circle(img, Vector2(center.x, center.y + float(safe_size) * 0.14), maxf(2.0, float(safe_size) * 0.09), rim)
	else:
		# Zombie jaw accent
		_draw_rect(
			img,
			int(roundf(center.x - float(safe_size) * 0.14)),
			int(roundf(center.y + float(safe_size) * 0.12)),
			int(roundf(float(safe_size) * 0.28)),
			maxi(2, int(roundf(float(safe_size) * 0.08))),
			Color(0.24, 0.14, 0.16, 1.0)
		)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_fallback_icon_cache[key] = weakref(tex)
	return tex


static func _entity_accent_color(category: String, entity_id: String) -> Color:
	if category == "plant":
		match entity_id:
			"peashooter":
				return Color(0.32, 0.80, 0.24, 1.0)
			"sunflower":
				return Color(0.99, 0.82, 0.18, 1.0)
			"wall_nut":
				return Color(0.75, 0.53, 0.28, 1.0)
			"potato_mine":
				return Color(0.72, 0.58, 0.36, 1.0)
			"cherry_bomb":
				return Color(0.88, 0.18, 0.20, 1.0)
			"pea_sunflower":
				return Color(0.84, 0.86, 0.22, 1.0)
			"pea_nut":
				return Color(0.56, 0.68, 0.26, 1.0)
			"cherry_shooter":
				return Color(0.92, 0.28, 0.38, 1.0)
			"cherry_nut":
				return Color(0.85, 0.26, 0.22, 1.0)
			"potato_nut":
				return Color(0.76, 0.48, 0.26, 1.0)
			"sun_nut":
				return Color(0.95, 0.74, 0.24, 1.0)
			"sun_bomb":
				return Color(1.0, 0.60, 0.15, 1.0)
			"pea_mine":
				return Color(0.52, 0.72, 0.30, 1.0)
			"sun_mine":
				return Color(0.95, 0.80, 0.30, 1.0)
			"cherry_mine":
				return Color(0.86, 0.22, 0.32, 1.0)
			"super_cherry_shooter":
				return Color(0.96, 0.18, 0.44, 1.0)
			"double_shooter":
				return Color(0.28, 0.78, 0.20, 1.0)
			"twin_sunflower":
				return Color(1.0, 0.84, 0.16, 1.0)
			"big_wall_nut":
				return Color(0.72, 0.48, 0.24, 1.0)
			"gatling_pea":
				return Color(0.26, 0.64, 0.22, 1.0)
			"double_cherry":
				return Color(0.90, 0.20, 0.30, 1.0)
			"cherry_gatling":
				return Color(0.98, 0.26, 0.18, 1.0)
			"super_sun_nut":
				return Color(1.0, 0.82, 0.18, 1.0)
			"twin_sun_pea":
				return Color(0.94, 0.88, 0.22, 1.0)
			"cherry_pea_nut":
				return Color(0.88, 0.22, 0.24, 1.0)
			_:
				return Color(0.34, 0.76, 0.38, 1.0)
	match entity_id:
		"normal_zombie":
			return Color(0.52, 0.62, 0.47, 1.0)
		"flag_zombie":
			return Color(0.78, 0.30, 0.28, 1.0)
		"cone_zombie":
			return Color(0.94, 0.52, 0.16, 1.0)
		"bucket_zombie":
			return Color(0.64, 0.69, 0.74, 1.0)
		"polevaulter_zombie":
			return Color(0.84, 0.26, 0.34, 1.0)
		"peashooter_zombie":
			return Color(0.36, 0.76, 0.34, 1.0)
		"wall_nut_zombie":
			return Color(0.74, 0.52, 0.30, 1.0)
		"cherry_nut_zombie":
			return Color(0.86, 0.24, 0.26, 1.0)
		_:
			return Color(0.54, 0.60, 0.48, 1.0)


static func get_sun_icon(size: int = 52) -> Texture2D:
	var key: String = "sun|%d" % size
	var cached: Texture2D = _get_weak_cached_texture(_ui_icon_cache, key)
	if cached != null:
		return cached

	var s: int = clampi(size, 16, 128)
	var img: Image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var c: Vector2 = Vector2(float(s) * 0.5, float(s) * 0.5)
	var core_r: float = float(s) * 0.29
	var ray_r: float = float(s) * 0.47

	for y: int in range(s):
		for x: int in range(s):
			var p: Vector2 = Vector2(float(x) + 0.5, float(y) + 0.5)
			var v: Vector2 = p - c
			var d: float = v.length()
			var angle: float = atan2(v.y, v.x)
			var ray_wave: float = 0.5 + 0.5 * cos(angle * 10.0)
			var max_r: float = lerpf(core_r * 1.15, ray_r, ray_wave * ray_wave)
			if d <= max_r:
				var col: Color
				if d <= core_r * 0.72:
					col = Color(1.0, 0.98, 0.62, 1.0)
				elif d <= core_r:
					col = Color(1.0, 0.84, 0.18, 1.0)
				else:
					col = Color(0.98, 0.62, 0.08, 1.0)
				col.a = clampf(max_r - d + 0.6, 0.0, 1.0)
				img.set_pixel(x, y, col)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_ui_icon_cache[key] = weakref(tex)
	return tex


static func get_shovel_icon(size: int = 56) -> Texture2D:
	var key: String = "shovel|%d" % size
	var cached: Texture2D = _get_weak_cached_texture(_ui_icon_cache, key)
	if cached != null:
		return cached

	var s: int = clampi(size, 20, 128)
	var img: Image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var sf: float = float(s)

	# Draw diagonal handle (top-right to center) and silver scoop blade (bottom-left)
	for y: int in range(s):
		for x: int in range(s):
			var nx: float = (float(x) + 0.5) / sf
			var ny: float = (float(y) + 0.5) / sf
			# Rotated coordinates along diagonal from bottom-left (0,1) to top-right (1,0)
			var along: float = (nx + (1.0 - ny)) * 0.5
			var perp: float = absf((nx - (1.0 - ny)) * 0.5)

			# Wooden handle
			if along >= 0.44 and along <= 0.84 and perp <= 0.055:
				var handle_col: Color = Color(0.64, 0.38, 0.16, 1.0)
				if perp > 0.036:
					handle_col = Color(0.36, 0.19, 0.07, 1.0)
				img.set_pixel(x, y, handle_col)
			# D-grip at top-right
			elif along > 0.82 and along <= 0.94 and perp <= 0.13 and (perp >= 0.075 or along >= 0.89 or along <= 0.86):
				img.set_pixel(x, y, Color(0.76, 0.48, 0.22, 1.0))
			# Steel blade at bottom-left
			elif along >= 0.10 and along <= 0.48:
				var blade_half_w: float = lerpf(0.02, 0.18, clampf((along - 0.10) / 0.24, 0.0, 1.0))
				if along > 0.42:
					blade_half_w = lerpf(0.18, 0.07, (along - 0.42) / 0.06)
				if perp <= blade_half_w:
					var steel: Color = Color(0.78, 0.84, 0.90, 1.0)
					if perp > blade_half_w - 0.03:
						steel = Color(0.36, 0.42, 0.48, 1.0)
					elif (nx - (1.0 - ny)) < 0.0:
						steel = Color(0.90, 0.94, 0.98, 1.0)
					img.set_pixel(x, y, steel)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_ui_icon_cache[key] = weakref(tex)
	return tex


static func get_flag_icon(size: int = 32, active: bool = false) -> Texture2D:
	var key: String = "flag|%d|%s" % [size, str(active)]
	var cached: Texture2D = _get_weak_cached_texture(_ui_icon_cache, key)
	if cached != null:
		return cached

	var s: int = clampi(size, 16, 96)
	var img: Image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	# Flag pole
	var pole_x: int = int(roundf(float(s) * 0.24))
	var pole_w: int = maxi(2, int(roundf(float(s) * 0.10)))
	_draw_rect(img, pole_x, int(roundf(float(s) * 0.12)), pole_w, int(roundf(float(s) * 0.80)), Color(0.90, 0.78, 0.48, 1.0))
	_draw_circle(img, Vector2(float(pole_x + pole_w / 2), float(s) * 0.12), maxf(2.0, float(s) * 0.09), GOLD_BRIGHT)

	# Crimson/gold banner pennant
	var flag_col: Color = Color(0.96, 0.24, 0.20, 1.0) if active else Color(0.78, 0.16, 0.16, 1.0)
	var border_col: Color = GOLD_BRIGHT if active else Color(0.45, 0.08, 0.08, 1.0)
	var top_y: int = int(roundf(float(s) * 0.14))
	var bot_y: int = int(roundf(float(s) * 0.58))
	var start_x: int = pole_x + pole_w
	var end_x: int = int(roundf(float(s) * 0.90))
	for y: int in range(top_y, bot_y):
		var ty: float = float(y - top_y) / maxf(1.0, float(bot_y - top_y))
		var notch_indent: int = int(roundf((1.0 - absf(ty - 0.5) * 2.0) * float(s) * 0.14))
		var row_end: int = end_x - notch_indent
		for x: int in range(start_x, row_end):
			var is_edge: bool = (y == top_y or y == bot_y - 1 or x >= row_end - 2)
			img.set_pixel(x, y, border_col if is_edge else flag_col)

	# Small skull/emblem dot on banner
	_draw_circle(img, Vector2(float(start_x) + float(end_x - start_x) * 0.34, float(top_y + bot_y) * 0.5), maxf(2.0, float(s) * 0.09), Color(1.0, 0.96, 0.86, 1.0))

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_ui_icon_cache[key] = weakref(tex)
	return tex


static func get_book_icon(size: int = 40) -> Texture2D:
	var key: String = "book|%d" % size
	var cached: Texture2D = _get_weak_cached_texture(_ui_icon_cache, key)
	if cached != null:
		return cached

	var s: int = clampi(size, 16, 96)
	var img: Image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var m: int = maxi(2, int(roundf(float(s) * 0.12)))
	var w: int = s - m * 2
	var h: int = s - m * 2
	# Leather cover
	_draw_rect(img, m, m, w, h, Color(0.55, 0.24, 0.10, 1.0))
	# Gold trim border
	_draw_rect(img, m, m, w, 2, GOLD_BRIGHT)
	_draw_rect(img, m, m + h - 2, w, 2, GOLD_BRIGHT)
	_draw_rect(img, m, m, 2, h, GOLD_BRIGHT)
	_draw_rect(img, m + w - 2, m, 2, h, GOLD_BRIGHT)
	# Spine & parchment page edges
	_draw_rect(img, m + 3, m + 3, maxi(3, w / 5), h - 6, Color(0.36, 0.14, 0.05, 1.0))
	_draw_rect(img, m + w - 5, m + 4, 3, h - 8, PARCHMENT_BG)
	# Gold fusion emblem on cover
	_draw_circle(img, Vector2(float(s) * 0.58, float(s) * 0.50), maxf(3.0, float(s) * 0.16), GOLD_BRIGHT)
	_draw_circle(img, Vector2(float(s) * 0.58, float(s) * 0.50), maxf(2.0, float(s) * 0.09), EMERALD_MAIN)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_ui_icon_cache[key] = weakref(tex)
	return tex


static func get_star_icon(size: int = 28, filled: bool = true) -> Texture2D:
	var key: String = "star|%d|%s" % [size, str(filled)]
	var cached: Texture2D = _get_weak_cached_texture(_ui_icon_cache, key)
	if cached != null:
		return cached

	var s: int = clampi(size, 14, 96)
	var img: Image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var c: Vector2 = Vector2(float(s) * 0.5, float(s) * 0.52)
	var outer_r: float = float(s) * 0.44
	var inner_r: float = float(s) * 0.20

	var fill_col: Color = Color(1.0, 0.84, 0.18, 1.0) if filled else Color(0.55, 0.50, 0.42, 0.45)
	var edge_col: Color = Color(0.76, 0.46, 0.05, 1.0) if filled else Color(0.36, 0.30, 0.24, 0.7)

	for y: int in range(s):
		for x: int in range(s):
			var p: Vector2 = Vector2(float(x) + 0.5, float(y) + 0.5)
			var v: Vector2 = p - c
			var d: float = v.length()
			var ang: float = atan2(v.y, v.x) + PI * 0.5
			var sector: float = fposmod(ang, TAU / 5.0) / (TAU / 5.0)
			var star_t: float = absf(sector - 0.5) * 2.0
			var max_r: float = lerpf(inner_r, outer_r, star_t)
			if d <= max_r:
				var col: Color = edge_col if d > max_r - 1.8 else fill_col
				col.a = minf(col.a, clampf(max_r - d + 0.6, 0.0, 1.0))
				img.set_pixel(x, y, col)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_ui_icon_cache[key] = weakref(tex)
	return tex


static func get_plant_food_icon(size: int = 56, lit: bool = true) -> Texture2D:
	var key: String = "plant_food|%d|%s" % [size, str(lit)]
	var cached: Texture2D = _get_weak_cached_texture(_ui_icon_cache, key)
	if cached != null:
		return cached

	var s: int = clampi(size, 20, 128)
	var img: Image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var sf: float = float(s)

	var col_core: Color = Color(0.76, 1.0, 0.42, 1.0) if lit else Color(0.24, 0.34, 0.25, 0.55)
	var col_mid: Color = Color(0.20, 0.88, 0.34, 1.0) if lit else Color(0.16, 0.24, 0.17, 0.50)
	var col_edge: Color = Color(0.05, 0.44, 0.16, 1.0) if lit else Color(0.09, 0.15, 0.10, 0.50)

	for y: int in range(s):
		for x: int in range(s):
			var nx: float = ((float(x) + 0.5) / sf) * 2.0 - 1.0
			var ny: float = ((float(y) + 0.5) / sf) * 2.0 - 1.0
			# Rotate leaf diagonally (-35 deg)
			var u: float = nx * 0.82 - ny * 0.57
			var v: float = nx * 0.57 + ny * 0.82
			if u >= -0.78 and u <= 0.82:
				var t: float = (u + 0.78) / 1.60
				var half_w: float = sin(t * PI) * 0.52 * (1.0 - 0.18 * t)
				var av: float = absf(v)
				if av <= half_w:
					var edge_t: float = av / maxf(0.001, half_w)
					var col: Color = col_core.lerp(col_mid, clampf(edge_t * 0.9, 0.0, 1.0))
					if edge_t > 0.78:
						col = col_edge
					elif av < 0.055 and lit:
						col = Color(0.92, 1.0, 0.72, 1.0)
					col.a = minf(col.a, clampf((half_w - av) * sf * 0.35 + 0.5, 0.0, 1.0))
					img.set_pixel(x, y, col)
			# Small stem at bottom-left
			if u >= -0.92 and u < -0.70 and absf(v) <= 0.065:
				img.set_pixel(x, y, col_edge)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_ui_icon_cache[key] = weakref(tex)
	return tex


static func get_zombie_head_icon(size: int = 44) -> Texture2D:
	var key: String = "zombie_head|%d" % size
	var cached: Texture2D = _get_weak_cached_texture(_ui_icon_cache, key)
	if cached != null:
		return cached

	var s: int = clampi(size, 20, 128)
	var img: Image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var c: Vector2 = Vector2(float(s) * 0.5, float(s) * 0.48)
	var r: float = float(s) * 0.41

	# Outer dark outline + pale green zombie cranium
	_draw_circle(img, c, r, Color(0.10, 0.14, 0.08, 1.0))
	_draw_circle(img, c, r * 0.88, Color(0.55, 0.67, 0.47, 1.0))
	_draw_circle(img, c + Vector2(-r * 0.12, -r * 0.18), r * 0.56, Color(0.66, 0.77, 0.56, 1.0))
	# Asymmetric goofy PvZ zombie eyes (left big, right smaller)
	_draw_circle(img, c + Vector2(-r * 0.32, -r * 0.05), r * 0.25, Color(0.98, 0.96, 0.84, 1.0))
	_draw_circle(img, c + Vector2(r * 0.26, -r * 0.08), r * 0.19, Color(0.98, 0.96, 0.84, 1.0))
	_draw_circle(img, c + Vector2(-r * 0.36, -r * 0.05), r * 0.10, Color(0.08, 0.06, 0.06, 1.0))
	_draw_circle(img, c + Vector2(r * 0.22, -r * 0.08), r * 0.08, Color(0.08, 0.06, 0.06, 1.0))
	# Grinning mouth + tooth
	_draw_rect(img, int(roundf(c.x - r * 0.38)), int(roundf(c.y + r * 0.26)), int(roundf(r * 0.76)), maxi(3, int(roundf(r * 0.22))), Color(0.24, 0.11, 0.12, 1.0))
	_draw_rect(img, int(roundf(c.x - r * 0.18)), int(roundf(c.y + r * 0.26)), maxi(2, int(roundf(r * 0.16))), maxi(2, int(roundf(r * 0.12))), Color(0.95, 0.94, 0.82, 1.0))
	_draw_rect(img, int(roundf(c.x + r * 0.10)), int(roundf(c.y + r * 0.26)), maxi(2, int(roundf(r * 0.15))), maxi(2, int(roundf(r * 0.11))), Color(0.95, 0.94, 0.82, 1.0))

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_ui_icon_cache[key] = weakref(tex)
	return tex


static func _draw_circle(img: Image, center: Vector2, radius: float, color: Color) -> void:
	var min_x: int = maxi(0, int(floorf(center.x - radius - 1.0)))
	var max_x: int = mini(img.get_width() - 1, int(ceilf(center.x + radius + 1.0)))
	var min_y: int = maxi(0, int(floorf(center.y - radius - 1.0)))
	var max_y: int = mini(img.get_height() - 1, int(ceilf(center.y + radius + 1.0)))
	for y: int in range(min_y, max_y + 1):
		for x: int in range(min_x, max_x + 1):
			var d: float = Vector2(float(x) + 0.5, float(y) + 0.5).distance_to(center)
			if d <= radius:
				img.set_pixel(x, y, color)


static func _draw_rect(img: Image, rx: int, ry: int, rw: int, rh: int, color: Color) -> void:
	var x0: int = maxi(0, rx)
	var y0: int = maxi(0, ry)
	var x1: int = mini(img.get_width(), rx + rw)
	var y1: int = mini(img.get_height(), ry + rh)
	for y: int in range(y0, y1):
		for x: int in range(x0, x1):
			img.set_pixel(x, y, color)
