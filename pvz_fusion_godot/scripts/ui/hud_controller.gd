class_name HudController
extends Control

## Authentic PvZ2-styled decoupled gameplay HUD controller (root of res://scenes/ui/hud.tscn).
## Layout on 1920x1080 reference (inside SafeAreaContainer):
##   - Top-Left (X=16..212, Y=12..92): Glossy spinning Sun Counter (publishes sun_hud_target_updated)
##   - Far-Left Rail (X=16..208, Y=102..840): 5 vertical horizontal PvZ2 Seed Packets (strictly X <= 214)
##   - Bottom-Left (X=16..212, Y=864..1064): 4-slot emerald Plant Food Tray (publishes plant_food_hud_target_updated)
##   - Top Center Sky Strip (X=220..1224, Y=0..175): Wide open painted sky/trees/fence + sleek stage pill
##   - Top-Right (X=1238..1908, Y=8..130): Glossy HIG-44pt Shovel / 1x-2x Speed / Mute / Almanac / Levels bar
##   - Bottom-Right (X=1646..1908, Y=990..1066): Compact PvZ2 right-to-left Wave Progress Bar (zero tile overlap!)
##   - Center: Bold comic "READY..." / "SET..." / "PLANT!" & Huge/Final Wave slam banners + Victory/Defeat modals
## Communicates exclusively through EventBus signals and read-only FusionRegistry lookups.

const SEED_PACKET_SCENE: PackedScene = preload("res://scenes/ui/seed_packet.tscn")
const LEFT_RAIL_MAX_X: float = 212.0

var _current_level: LevelData = null
var _current_level_number: int = 1
var _current_sun: int = 500
var _speed_multiplier: float = 1.0
var _shovel_active: bool = false
var _audio_muted: bool = false
var _plant_food_selected: bool = false
var _selected_plant_id: String = ""
var _intro_stage: String = "complete"
var _intro_blocking: bool = false
var _active_banner_kind: String = ""
var _total_waves: int = 10
var _current_wave: int = 0
var _flag_wave_indices: Array[int] = []
var _flag_markers: Array[TextureRect] = []
var _seed_packets: Array[SeedPacket] = []
var _packets_by_id: Dictionary = {}
var _signals_connected: bool = false
var _viewport_connected: bool = false
var _ui_built: bool = false

# Left Rail: Sun Counter + Vertical Seed Rail + Plant Food Tray
var _safe_area_root: SafeAreaContainer = null
var _sun_card: PanelContainer = null
var _sun_icon_rect: TextureRect = null
var _sun_value_label: Label = null
var _sun_delta_label: Label = null
var _sun_pop_tween: Tween = null
var _sun_delta_tween: Tween = null
var _seed_rail_panel: PanelContainer = null
var _seed_scroll: ScrollContainer = null
var _seed_column: VBoxContainer = null
var _plant_food_tray: PlantFoodTray = null

# Top Sky Strip Stage Pill & Toast
var _level_title_pill: PanelContainer = null
var _level_title_label: Label = null
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_tween: Tween = null

# Top-Right Utility Controls (PvZ2 Sculpted Circular Medallions)
var _btn_tex_green: Texture2D = null
var _btn_tex_gold: Texture2D = null
var _btn_tex_wood: Texture2D = null
var _shovel_button: Button = null
var _shovel_icon_rect: TextureRect = null
var _shovel_status_label: Label = null
var _speed_button: Button = null
var _speed_icon_rect: TextureRect = null
var _speed_value_label: Label = null
var _mute_button: Button = null
var _mute_icon_rect: TextureRect = null
var _mute_slash_rect: ColorRect = null
var _mute_status_label: Label = null
var _almanac_button: Button = null
var _almanac_badge_label: Label = null
var _levels_button: Button = null
var _levels_stage_label: Label = null

# Bottom-Right Right-to-Left Wave Progress Bar, Drag Ghost & Banners
var _wave_panel: PanelContainer = null
var _wave_label: Label = null
var _wave_status_label: Label = null
var _wave_fill: ColorRect = null
var _wave_zombie_head: TextureRect = null
var _flag_markers_layer: Control = null
var _drag_ghost_panel: PanelContainer = null
var _drag_ghost_icon: TextureRect = null
var _drag_ghost_active: bool = false
var _drag_ghost_pointer_index: int = -99
var _blocked_touch_indices: Dictionary = {}
var _banner_overlay: Control = null
var _banner_panel: PanelContainer = null
var _banner_label: Label = null
var _banner_tween: Tween = null
var _intro_hint_panel: PanelContainer = null

# Victory / Defeat Modal Overlay
var _modal_overlay: Control = null
var _modal_panel: PanelContainer = null
var _modal_title_label: Label = null
var _modal_subtitle_label: Label = null
var _modal_unlocks_row: HBoxContainer = null
var _modal_buttons_row: HBoxContainer = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_ensure_ui_built()
	_connect_event_bus()
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)
		_viewport_connected = true
	_refresh_almanac_badge()
	_refresh_shovel_style()
	_refresh_speed_style()
	_refresh_mute_style()
	call_deferred(&"publish_hud_targets")


func _exit_tree() -> void:
	_disconnect_event_bus()
	if _viewport_connected:
		var vp: Viewport = get_viewport()
		if vp != null and vp.size_changed.is_connected(_on_viewport_resized):
			vp.size_changed.disconnect(_on_viewport_resized)
		_viewport_connected = false
	if not is_equal_approx(Engine.time_scale, 1.0):
		Engine.time_scale = 1.0


func _process(delta: float) -> void:
	if _sun_icon_rect != null and not _is_paused_or_modal_open():
		_sun_icon_rect.rotation = fmod(_sun_icon_rect.rotation + delta * 0.42, TAU)


func _unhandled_input(event: InputEvent) -> void:
	# Prevent native iOS touches STARTING on blocking HUD controls or modals from falling through
	# to TouchInputController._unhandled_input() before emulated mouse clicks reach Buttons.
	# Track gesture ownership by touch index so lawn drags releasing over HUD are never swallowed.
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.device != InputEvent.DEVICE_ID_EMULATION:
			if _modal_overlay != null and _modal_overlay.visible:
				if not st.pressed or st.canceled:
					_blocked_touch_indices.erase(st.index)
				get_viewport().set_input_as_handled()
				return
			if st.pressed and not st.canceled:
				if is_point_over_blocking_hud(st.position):
					_blocked_touch_indices[st.index] = true
					get_viewport().set_input_as_handled()
					return
			elif _blocked_touch_indices.has(st.index):
				_blocked_touch_indices.erase(st.index)
				get_viewport().set_input_as_handled()
				return
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		if sd.device != InputEvent.DEVICE_ID_EMULATION:
			if (_modal_overlay != null and _modal_overlay.visible) or _blocked_touch_indices.has(sd.index):
				get_viewport().set_input_as_handled()
				return

	if _is_paused_or_modal_open():
		return
	if event.is_action_pressed(&"ui_cancel"):
		if not _selected_plant_id.is_empty():
			_clear_packet_selection_visuals()
			UiTheme.emit_bus0(self, &"seed_selection_cleared")
			UiTheme.emit_bus1(self, &"sfx_requested", "ui_cancel")
			get_viewport().set_input_as_handled()
		elif _shovel_active:
			_shovel_active = false
			_refresh_shovel_style()
			UiTheme.emit_bus1(self, &"shovel_toggled", false)
			UiTheme.emit_bus1(self, &"sfx_requested", "ui_cancel")
			get_viewport().set_input_as_handled()
		elif _plant_food_selected:
			_plant_food_selected = false
			if _plant_food_tray != null:
				_plant_food_tray.set_selected(false)
			UiTheme.emit_bus1(self, &"plant_food_selected", false)
			UiTheme.emit_bus1(self, &"sfx_requested", "ui_cancel")
			get_viewport().set_input_as_handled()


func _is_paused_or_modal_open() -> bool:
	if _modal_overlay != null and _modal_overlay.visible:
		return true
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null and tree.paused:
			return true
	return false


func _is_gameplay_input_blocked() -> bool:
	return _intro_blocking or _is_paused_or_modal_open()


func _sync_gesture_input_locks() -> void:
	var blocked: bool = _intro_blocking or (_modal_overlay != null and _modal_overlay.visible)
	for pkt: SeedPacket in _seed_packets:
		if is_instance_valid(pkt):
			pkt.set_input_blocked(blocked)
	if _plant_food_tray != null and is_instance_valid(_plant_food_tray):
		_plant_food_tray.set_input_blocked(blocked)


func _cancel_seed_packet_gestures_only() -> void:
	for pkt: SeedPacket in _seed_packets:
		if is_instance_valid(pkt):
			pkt.cancel_active_drag()


func _cancel_all_seed_packet_gestures() -> void:
	_cancel_seed_packet_gestures_only()
	if _plant_food_tray != null and is_instance_valid(_plant_food_tray):
		_plant_food_tray.cancel_active_drag()


func _clear_all_selections_silently() -> void:
	_cancel_all_seed_packet_gestures()
	_hide_drag_ghost()
	_blocked_touch_indices.clear()
	_clear_packet_selection_visuals()
	_shovel_active = false
	_refresh_shovel_style()
	_plant_food_selected = false
	if _plant_food_tray != null and is_instance_valid(_plant_food_tray):
		_plant_food_tray.set_selected(false)


func is_point_over_blocking_hud(viewport_pos: Vector2) -> bool:
	if not is_visible_in_tree():
		return false
	if _modal_overlay != null and _modal_overlay.visible:
		return true
	var controls: Array[Control] = [
		_sun_card,
		_seed_rail_panel,
		_plant_food_tray,
		_shovel_button,
		_speed_button,
		_mute_button,
		_almanac_button,
		_levels_button,
	]
	for ctrl: Control in controls:
		if _is_viewport_point_in_control(ctrl, viewport_pos):
			return true
	return false


func _is_viewport_point_in_control(ctrl: Control, viewport_pos: Vector2) -> bool:
	if ctrl == null or not is_instance_valid(ctrl) or not ctrl.is_visible_in_tree():
		return false
	var xform: Transform2D = ctrl.get_global_transform_with_canvas()
	if not xform.is_finite() or is_zero_approx(xform.determinant()):
		return false
	var local_pos: Vector2 = xform.affine_inverse() * viewport_pos
	var bounds: Vector2 = ctrl.size
	if bounds.x <= 1.0 or bounds.y <= 1.0:
		bounds = ctrl.custom_minimum_size
	return Rect2(Vector2.ZERO, bounds).has_point(local_pos)


# ------------------------------------------------------------------------------
# Public Contract for main_controller.gd
# ------------------------------------------------------------------------------

func setup_for_level(level_data: LevelData, initial_sun: int) -> void:
	_ensure_ui_built()
	_current_level = level_data
	_current_sun = maxi(0, initial_sun)
	_selected_plant_id = ""
	_shovel_active = false
	_plant_food_selected = false
	_intro_stage = "complete"
	_intro_blocking = false
	_current_wave = 0
	_cancel_all_seed_packet_gestures()
	reset_speed_to_normal()
	_hide_modal()
	_hide_center_banner()
	if _intro_hint_panel != null:
		_intro_hint_panel.visible = false
	if _plant_food_tray != null:
		_plant_food_tray.set_input_blocked(false)
		_plant_food_tray.set_selected(false)
	_refresh_shovel_style()
	_update_sun_display(_current_sun, 0, false)

	if level_data != null:
		_current_level_number = level_data.level_number
		_total_waves = maxi(1, level_data.wave_count)
		var stage_name: String = level_data.display_name if not level_data.display_name.is_empty() else ("Level %d" % level_data.level_number)
		var colon_idx: int = stage_name.find(":")
		var short_name: String = stage_name.substr(colon_idx + 1).strip_edges() if colon_idx >= 0 else stage_name
		if _level_title_label != null:
			_level_title_label.text = "1-%d • %s" % [level_data.level_number, short_name]
		if _levels_stage_label != null:
			_levels_stage_label.text = "1-%d" % level_data.level_number
	else:
		_current_level_number = 1
		_total_waves = 10
		if _level_title_label != null:
			_level_title_label.text = "1-1 • Day Lawn"
		if _levels_stage_label != null:
			_levels_stage_label.text = "1-1"

	_rebuild_seed_packets(level_data)
	_rebuild_wave_bar(level_data)
	_refresh_almanac_badge()
	publish_hud_targets()
	call_deferred(&"publish_hud_targets")


func reset_speed_to_normal() -> void:
	var changed: bool = not is_equal_approx(_speed_multiplier, 1.0) or not is_equal_approx(Engine.time_scale, 1.0)
	_speed_multiplier = 1.0
	Engine.time_scale = 1.0
	_refresh_speed_style()
	if changed:
		UiTheme.emit_bus1(self, &"game_speed_changed", 1.0)


func publish_hud_targets() -> void:
	if not is_inside_tree():
		return
	var sun_center: Vector2 = Vector2(54.0, 52.0)
	if _sun_icon_rect != null and is_instance_valid(_sun_icon_rect):
		var icon_half: Vector2 = _sun_icon_rect.size * 0.5
		if icon_half.x <= 1.0 or icon_half.y <= 1.0:
			icon_half = _sun_icon_rect.custom_minimum_size * 0.5
		sun_center = _sun_icon_rect.get_global_transform_with_canvas() * icon_half
	UiTheme.emit_bus1(self, &"sun_hud_target_updated", sun_center)

	var pf_center: Vector2 = Vector2(114.0, 964.0)
	if _plant_food_tray != null and is_instance_valid(_plant_food_tray):
		pf_center = _plant_food_tray.get_tray_center_viewport()
	UiTheme.emit_bus1(self, &"plant_food_hud_target_updated", pf_center)


# ------------------------------------------------------------------------------
# Read-only Inspection Helpers (used by UI verification tests)
# ------------------------------------------------------------------------------

func get_seed_packets() -> Array[SeedPacket]:
	var copy: Array[SeedPacket] = []
	for pkt: SeedPacket in _seed_packets:
		copy.append(pkt)
	return copy


func get_seed_packet(plant_id: String) -> SeedPacket:
	var raw: Variant = _packets_by_id.get(plant_id, null)
	if raw is SeedPacket:
		return raw as SeedPacket
	return null


func get_plant_food_tray() -> PlantFoodTray:
	return _plant_food_tray


func get_left_rail_max_x() -> float:
	var max_x: float = 0.0
	if _sun_card != null:
		max_x = maxf(max_x, _sun_card.offset_right)
	if _seed_rail_panel != null:
		max_x = maxf(max_x, _seed_rail_panel.offset_right)
	if _plant_food_tray != null:
		max_x = maxf(max_x, _plant_food_tray.offset_right)
	return max_x


func get_wave_fill_left_anchor() -> float:
	return _wave_fill.anchor_left if _wave_fill != null else 1.0


func get_zombie_head_anchor_x() -> float:
	return _wave_zombie_head.anchor_left if _wave_zombie_head != null else 1.0


func get_intro_stage() -> String:
	return _intro_stage


func is_intro_blocking() -> bool:
	return _intro_blocking


func get_current_sun() -> int:
	return _current_sun


func get_speed_multiplier() -> float:
	return _speed_multiplier


func is_shovel_active() -> bool:
	return _shovel_active


func get_flag_marker_count() -> int:
	return _flag_markers.size()


func is_modal_visible() -> bool:
	return _modal_overlay != null and _modal_overlay.visible


func is_banner_visible() -> bool:
	return _banner_panel != null and _banner_panel.visible


func get_wave_label_text() -> String:
	return _wave_label.text if _wave_label != null else ""


func get_banner_text() -> String:
	return _banner_label.text if _banner_label != null else ""


func get_almanac_badge_text() -> String:
	return _almanac_badge_label.text if _almanac_badge_label != null else ""


func trigger_shovel_press() -> void:
	_on_shovel_button_pressed()


func trigger_speed_press() -> void:
	_on_speed_button_pressed()


func trigger_almanac_press() -> void:
	_on_almanac_button_pressed()


func trigger_levels_press() -> void:
	_on_levels_button_pressed()


func trigger_mute_press() -> void:
	_on_mute_button_pressed()


func is_audio_muted() -> bool:
	return _audio_muted


func is_drag_ghost_visible() -> bool:
	return _drag_ghost_panel != null and _drag_ghost_panel.visible


func get_wave_panel_rect_in_safe_area() -> Rect2:
	if _wave_panel == null:
		return Rect2()
	var w: float = _wave_panel.size.x if _wave_panel.size.x > 1.0 else (_wave_panel.offset_right - _wave_panel.offset_left)
	var h: float = _wave_panel.size.y if _wave_panel.size.y > 1.0 else (_wave_panel.offset_bottom - _wave_panel.offset_top)
	return Rect2(_wave_panel.position, Vector2(w, h))


func get_wave_panel_left_offset() -> float:
	return _wave_panel.offset_left if _wave_panel != null else 0.0


func get_seed_rail_rect_in_safe_area(override_safe_h: float = -1.0) -> Rect2:
	if _seed_rail_panel == null:
		return Rect2()
	var safe_h: float = override_safe_h if override_safe_h > 100.0 else (_safe_area_root.size.y if (_safe_area_root != null and _safe_area_root.size.y > 100.0) else 1080.0)
	var x0: float = _seed_rail_panel.offset_left
	var y0: float = _seed_rail_panel.offset_top
	var x1: float = _seed_rail_panel.offset_right
	var y1: float = safe_h + _seed_rail_panel.offset_bottom
	return Rect2(Vector2(x0, y0), Vector2(maxf(0.0, x1 - x0), maxf(0.0, y1 - y0)))


func get_plant_food_rect_in_safe_area(override_safe_h: float = -1.0) -> Rect2:
	if _plant_food_tray == null:
		return Rect2()
	var safe_h: float = override_safe_h if override_safe_h > 100.0 else (_safe_area_root.size.y if (_safe_area_root != null and _safe_area_root.size.y > 100.0) else 1080.0)
	var x0: float = _plant_food_tray.offset_left
	var y0: float = safe_h + _plant_food_tray.offset_top
	var x1: float = _plant_food_tray.offset_right
	var y1: float = safe_h + _plant_food_tray.offset_bottom
	return Rect2(Vector2(x0, y0), Vector2(maxf(0.0, x1 - x0), maxf(0.0, y1 - y0)))


func get_utility_button_min_height() -> float:
	var btns: Array[Button] = [_shovel_button, _speed_button, _mute_button, _almanac_button, _levels_button]
	var min_h: float = 9999.0
	for btn: Button in btns:
		if btn != null:
			min_h = minf(min_h, btn.custom_minimum_size.y)
	return min_h if min_h < 9999.0 else 0.0


# ------------------------------------------------------------------------------
# UI Construction (Authentic PvZ2 HUD Layout)
# ------------------------------------------------------------------------------

func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true

	_safe_area_root = get_node_or_null("SafeAreaRoot") as SafeAreaContainer
	if _safe_area_root == null:
		_safe_area_root = SafeAreaContainer.new()
		_safe_area_root.name = "SafeAreaRoot"
		_safe_area_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_safe_area_root)
	if not _safe_area_root.resized.is_connected(_on_viewport_resized):
		_safe_area_root.resized.connect(_on_viewport_resized)

	_build_left_sun_counter()
	_build_left_seed_rail()
	_build_bottom_left_plant_food_tray()
	_build_top_sky_stage_pill()
	_build_top_right_utility_bar()
	_build_toast_overlay()
	_build_bottom_right_wave_bar()
	_build_drag_ghost()
	_build_banner_overlay()
	_build_modal_overlay()


func _build_left_sun_counter() -> void:
	# Authentic PvZ2 sculpted oak-and-emerald Sun Bank (X = 8..212, Y = 8..82) with protruding 3D spinning Sun!
	_sun_card = PanelContainer.new()
	_sun_card.name = "SunCounterCard"
	_sun_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_sun_card.anchor_left = 0.0
	_sun_card.anchor_top = 0.0
	_sun_card.anchor_right = 0.0
	_sun_card.anchor_bottom = 0.0
	_sun_card.offset_left = 8.0
	_sun_card.offset_top = 8.0
	_sun_card.offset_right = LEFT_RAIL_MAX_X
	_sun_card.offset_bottom = 82.0
	_sun_card.pivot_offset = Vector2(102.0, 37.0)
	var sun_bank_tex: Texture2D = UiTheme.load_ui_texture("hud_sun_bank")
	if sun_bank_tex != null:
		_sun_card.add_theme_stylebox_override(&"panel", UiTheme.make_empty_stylebox(0, 0))
	else:
		_sun_card.add_theme_stylebox_override(
			&"panel",
			UiTheme.make_panel_style(Color(0.10, 0.25, 0.20, 0.96), UiTheme.GOLD_BRIGHT, 4, 18, 6, 8, 5)
		)
	_safe_area_root.add_child(_sun_card)

	var sun_layout: Control = Control.new()
	sun_layout.name = "SunBankLayout"
	sun_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sun_layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sun_layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sun_card.add_child(sun_layout)

	if sun_bank_tex != null:
		var bank_bg: TextureRect = TextureRect.new()
		bank_bg.name = "SunBankBg"
		bank_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bank_bg.anchor_left = 0.04
		bank_bg.anchor_top = 0.08
		bank_bg.anchor_right = 1.0
		bank_bg.anchor_bottom = 0.92
		bank_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bank_bg.stretch_mode = TextureRect.STRETCH_SCALE
		bank_bg.texture = sun_bank_tex
		sun_layout.add_child(bank_bg)

	_sun_icon_rect = TextureRect.new()
	_sun_icon_rect.name = "SunIcon"
	_sun_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sun_icon_rect.texture = UiTheme.get_ui_icon("sun_orb", 84)
	_sun_icon_rect.anchor_left = 0.0
	_sun_icon_rect.anchor_top = 0.0
	_sun_icon_rect.anchor_right = 0.0
	_sun_icon_rect.anchor_bottom = 0.0
	_sun_icon_rect.offset_left = 0.0
	_sun_icon_rect.offset_top = 1.0
	_sun_icon_rect.offset_right = 72.0
	_sun_icon_rect.offset_bottom = 73.0
	_sun_icon_rect.custom_minimum_size = Vector2(72.0, 72.0)
	_sun_icon_rect.pivot_offset = Vector2(36.0, 36.0)
	_sun_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sun_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sun_layout.add_child(_sun_icon_rect)

	_sun_value_label = Label.new()
	_sun_value_label.name = "SunValueLabel"
	_sun_value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sun_value_label.text = "500"
	_sun_value_label.anchor_left = 0.35
	_sun_value_label.anchor_top = 0.16
	_sun_value_label.anchor_right = 0.94
	_sun_value_label.anchor_bottom = 0.84
	_sun_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sun_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiTheme.style_label(_sun_value_label, 29, UiTheme.INK_DARK, 0)
	sun_layout.add_child(_sun_value_label)

	# Floating sun delta positioned cleanly to the RIGHT of the Sun Counter in open sky
	_sun_delta_label = Label.new()
	_sun_delta_label.name = "SunDeltaLabel"
	_sun_delta_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sun_delta_label.anchor_left = 0.0
	_sun_delta_label.anchor_top = 0.0
	_sun_delta_label.anchor_right = 0.0
	_sun_delta_label.anchor_bottom = 0.0
	_sun_delta_label.offset_left = 220.0
	_sun_delta_label.offset_top = 24.0
	_sun_delta_label.offset_right = 342.0
	_sun_delta_label.offset_bottom = 64.0
	_sun_delta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_sun_delta_label.visible = false
	UiTheme.style_label(_sun_delta_label, 28, UiTheme.GOLD_BRIGHT, 5)
	_safe_area_root.add_child(_sun_delta_label)


func _build_left_seed_rail() -> void:
	# Open PvZ2 left seed stack (X = 10..194, Y = 88..-138 anchored dynamically 6px above Plant Food tray!)
	_seed_rail_panel = PanelContainer.new()
	_seed_rail_panel.name = "SeedRailPanel"
	_seed_rail_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_seed_rail_panel.anchor_left = 0.0
	_seed_rail_panel.anchor_top = 0.0
	_seed_rail_panel.anchor_right = 0.0
	_seed_rail_panel.anchor_bottom = 1.0
	_seed_rail_panel.offset_left = 10.0
	_seed_rail_panel.offset_top = 88.0
	_seed_rail_panel.offset_right = 194.0
	_seed_rail_panel.offset_bottom = -138.0
	_seed_rail_panel.add_theme_stylebox_override(&"panel", UiTheme.make_empty_stylebox(2, 2))
	_safe_area_root.add_child(_seed_rail_panel)

	_seed_scroll = ScrollContainer.new()
	_seed_scroll.name = "SeedScroll"
	_seed_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_seed_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_seed_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_seed_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_seed_scroll.scroll_deadzone = 16
	_seed_scroll.follow_focus = false
	_seed_rail_panel.add_child(_seed_scroll)

	_seed_column = VBoxContainer.new()
	_seed_column.name = "SeedColumn"
	_seed_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seed_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_seed_column.alignment = BoxContainer.ALIGNMENT_CENTER
	_seed_column.add_theme_constant_override(&"separation", 5)
	_seed_scroll.add_child(_seed_column)


func _build_bottom_left_plant_food_tray() -> void:
	# Authentic horizontal 4-socket PvZ2 Plant Food capsule (X = 6..212, Y = 948..1066)
	_plant_food_tray = PlantFoodTray.new()
	_plant_food_tray.name = "PlantFoodTray"
	_plant_food_tray.anchor_left = 0.0
	_plant_food_tray.anchor_top = 1.0
	_plant_food_tray.anchor_right = 0.0
	_plant_food_tray.anchor_bottom = 1.0
	_plant_food_tray.offset_left = 6.0
	_plant_food_tray.offset_top = -132.0
	_plant_food_tray.offset_right = LEFT_RAIL_MAX_X
	_plant_food_tray.offset_bottom = -14.0
	_plant_food_tray.custom_minimum_size = Vector2(206.0, 118.0)
	_safe_area_root.add_child(_plant_food_tray)


func _build_top_sky_stage_pill() -> void:
	# Petite carved wooden stage badge tucked cleanly next to Sun Counter, leaving 85% of the sunny sky & fence wide open!
	var plaque_tex: Texture2D = UiTheme.load_ui_texture("hud_wood_plaque")
	_level_title_pill = PanelContainer.new()
	_level_title_pill.name = "LevelTitlePill"
	_level_title_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_title_pill.anchor_left = 0.0
	_level_title_pill.anchor_top = 0.0
	_level_title_pill.anchor_right = 0.0
	_level_title_pill.anchor_bottom = 0.0
	_level_title_pill.offset_left = 338.0
	_level_title_pill.offset_top = 10.0
	_level_title_pill.offset_right = 668.0
	_level_title_pill.offset_bottom = 58.0
	if plaque_tex != null:
		_level_title_pill.add_theme_stylebox_override(&"panel", UiTheme.make_texture_stylebox(plaque_tex, Color.WHITE, 26, 8))
	else:
		_level_title_pill.add_theme_stylebox_override(
			&"panel",
			UiTheme.make_panel_style(Color(0.08, 0.19, 0.14, 0.78), UiTheme.GOLD_TRIM, 2, 14, 3, 18, 5)
		)
	_safe_area_root.add_child(_level_title_pill)

	_level_title_label = Label.new()
	_level_title_label.name = "LevelTitleLabel"
	_level_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_title_label.text = "Day 1-1 • Modern Day"
	_level_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_level_title_label.clip_text = true
	_level_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UiTheme.style_label(_level_title_label, 16, Color(1.0, 0.97, 0.84, 1.0), 3)
	_level_title_pill.add_child(_level_title_label)


func _build_top_right_utility_bar() -> void:
	# Authentic PvZ2 sculpted glossy 3D circular buttons (each 124x124 >= 44pt HIG even on 375pt iPhones!)
	_btn_tex_green = UiTheme.load_ui_texture("hud_btn_green")
	_btn_tex_gold = UiTheme.load_ui_texture("hud_btn_gold")
	_btn_tex_wood = UiTheme.load_ui_texture("hud_btn_wood")

	var actions_row: HBoxContainer = HBoxContainer.new()
	actions_row.name = "ActionButtonsRow"
	actions_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions_row.anchor_left = 1.0
	actions_row.anchor_top = 0.0
	actions_row.anchor_right = 1.0
	actions_row.anchor_bottom = 0.0
	actions_row.offset_left = -674.0
	actions_row.offset_top = 6.0
	actions_row.offset_right = -10.0
	actions_row.offset_bottom = 134.0
	actions_row.alignment = BoxContainer.ALIGNMENT_END
	actions_row.add_theme_constant_override(&"separation", 10)
	_safe_area_root.add_child(actions_row)

	# 1. Shovel Circular Oak/Brass Button (pops golden & tilts shovel when active!)
	_shovel_button = _make_action_button("ShovelButton", Vector2(124.0, 124.0))
	_shovel_button.pressed.connect(_on_shovel_button_pressed)
	_shovel_button.tooltip_text = "Shovel (Dig up a plant)"
	actions_row.add_child(_shovel_button)

	_shovel_icon_rect = TextureRect.new()
	_shovel_icon_rect.name = "ShovelIcon"
	_shovel_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shovel_icon_rect.texture = UiTheme.get_ui_icon("shovel", 84)
	_shovel_icon_rect.anchor_left = 0.14
	_shovel_icon_rect.anchor_top = 0.14
	_shovel_icon_rect.anchor_right = 0.86
	_shovel_icon_rect.anchor_bottom = 0.86
	_shovel_icon_rect.pivot_offset = Vector2(44.0, 44.0)
	_shovel_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shovel_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_shovel_button.add_child(_shovel_icon_rect)

	_shovel_status_label = Label.new()
	_shovel_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shovel_status_label.anchor_left = 0.0
	_shovel_status_label.anchor_right = 1.0
	_shovel_status_label.anchor_top = 0.72
	_shovel_status_label.anchor_bottom = 1.0
	_shovel_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shovel_status_label.text = ""
	UiTheme.style_label(_shovel_status_label, 16, Color(1.0, 0.98, 0.56, 1.0), 4)
	_shovel_button.add_child(_shovel_status_label)

	# 2. Fast-Forward Circular Emerald / Gold Button (PvZ2 >> double-arrow icon!)
	_speed_button = _make_action_button("SpeedButton", Vector2(124.0, 124.0))
	_speed_button.pressed.connect(_on_speed_button_pressed)
	_speed_button.tooltip_text = "Toggle 1x / 2x Speed"
	actions_row.add_child(_speed_button)

	var ff_tex: Texture2D = UiTheme.load_ui_texture("hud_icon_fast_forward")
	if ff_tex != null:
		_speed_icon_rect = TextureRect.new()
		_speed_icon_rect.name = "SpeedIcon"
		_speed_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_speed_icon_rect.texture = ff_tex
		_speed_icon_rect.anchor_left = 0.22
		_speed_icon_rect.anchor_top = 0.18
		_speed_icon_rect.anchor_right = 0.80
		_speed_icon_rect.anchor_bottom = 0.74
		_speed_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_speed_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_speed_button.add_child(_speed_icon_rect)

	_speed_value_label = Label.new()
	_speed_value_label.name = "SpeedValueLabel"
	_speed_value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speed_value_label.text = "1x"
	_speed_value_label.anchor_left = 0.0
	_speed_value_label.anchor_right = 1.0
	_speed_value_label.anchor_top = 0.68
	_speed_value_label.anchor_bottom = 0.98
	_speed_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(_speed_value_label, 18, Color(1.0, 0.98, 0.86, 1.0), 4)
	_speed_button.add_child(_speed_value_label)

	# 3. Audio Mute Circular Speaker Button
	_mute_button = _make_action_button("MuteButton", Vector2(124.0, 124.0))
	_mute_button.pressed.connect(_on_mute_button_pressed)
	_mute_button.tooltip_text = "Toggle Audio"
	actions_row.add_child(_mute_button)

	var speaker_tex: Texture2D = UiTheme.load_ui_texture("hud_icon_speaker")
	if speaker_tex != null:
		_mute_icon_rect = TextureRect.new()
		_mute_icon_rect.name = "SpeakerIcon"
		_mute_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mute_icon_rect.texture = speaker_tex
		_mute_icon_rect.anchor_left = 0.21
		_mute_icon_rect.anchor_top = 0.22
		_mute_icon_rect.anchor_right = 0.81
		_mute_icon_rect.anchor_bottom = 0.78
		_mute_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_mute_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_mute_button.add_child(_mute_icon_rect)

	_mute_slash_rect = ColorRect.new()
	_mute_slash_rect.name = "MuteSlash"
	_mute_slash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mute_slash_rect.color = Color(0.95, 0.16, 0.14, 0.96)
	_mute_slash_rect.position = Vector2(24.0, 57.0)
	_mute_slash_rect.size = Vector2(76.0, 10.0)
	_mute_slash_rect.pivot_offset = Vector2(38.0, 5.0)
	_mute_slash_rect.rotation = -0.78
	_mute_slash_rect.visible = false
	_mute_button.add_child(_mute_slash_rect)

	_mute_status_label = Label.new()
	_mute_status_label.name = "MuteStatusLabel"
	_mute_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mute_status_label.text = ""
	_mute_status_label.anchor_left = 0.0
	_mute_status_label.anchor_right = 1.0
	_mute_status_label.anchor_top = 0.72
	_mute_status_label.anchor_bottom = 0.98
	_mute_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(_mute_status_label, 14, Color(1.0, 0.78, 0.72, 1.0), 3)
	_mute_button.add_child(_mute_status_label)

	# 4. Fusion Almanac Leather Book Button + Compact Gold Discovery Pill
	_almanac_button = _make_action_button("AlmanacButton", Vector2(124.0, 124.0))
	_almanac_button.pressed.connect(_on_almanac_button_pressed)
	_almanac_button.tooltip_text = "Fusion Almanac"
	if _btn_tex_wood != null:
		UiTheme.style_textured_button(_almanac_button, _btn_tex_wood)
	else:
		UiTheme.style_button(_almanac_button, Color(0.46, 0.25, 0.14, 0.96), UiTheme.GOLD_BRIGHT, Color.WHITE, 16, 15)
	actions_row.add_child(_almanac_button)

	var book_tex: Texture2D = UiTheme.load_ui_texture("hud_icon_almanac")
	if book_tex == null:
		book_tex = UiTheme.get_book_icon(64)
	var book_icon: TextureRect = TextureRect.new()
	book_icon.name = "AlmanacBookIcon"
	book_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	book_icon.texture = book_tex
	book_icon.anchor_left = 0.13
	book_icon.anchor_top = 0.09
	book_icon.anchor_right = 0.87
	book_icon.anchor_bottom = 0.83
	book_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	book_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_almanac_button.add_child(book_icon)

	var badge_pill: PanelContainer = PanelContainer.new()
	badge_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_pill.anchor_left = 0.22
	badge_pill.anchor_right = 0.96
	badge_pill.anchor_top = 0.70
	badge_pill.anchor_bottom = 0.98
	badge_pill.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(Color(0.20, 0.10, 0.04, 0.96), UiTheme.GOLD_BRIGHT, 2, 10, 2, 6, 1)
	)
	_almanac_button.add_child(badge_pill)

	_almanac_badge_label = Label.new()
	_almanac_badge_label.name = "AlmanacBadgeLabel"
	_almanac_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_almanac_badge_label.text = "0/11"
	_almanac_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_almanac_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiTheme.style_label(_almanac_badge_label, 15, UiTheme.GOLD_BRIGHT, 2)
	badge_pill.add_child(_almanac_badge_label)

	# 5. PvZ2 Pause / Levels Circular Emerald Button (Chunky painted || symbol!)
	_levels_button = _make_action_button("LevelsButton", Vector2(124.0, 124.0))
	_levels_button.pressed.connect(_on_levels_button_pressed)
	_levels_button.tooltip_text = "Pause / Select Level"
	if _btn_tex_green != null:
		UiTheme.style_textured_button(_levels_button, _btn_tex_green)
	else:
		UiTheme.style_button(_levels_button, Color(0.16, 0.36, 0.48, 0.96), UiTheme.GOLD_BRIGHT, Color.WHITE, 16, 15)
	actions_row.add_child(_levels_button)

	var pause_tex: Texture2D = UiTheme.load_ui_texture("hud_icon_pause")
	if pause_tex != null:
		var pause_icon: TextureRect = TextureRect.new()
		pause_icon.name = "PauseIcon"
		pause_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pause_icon.texture = pause_tex
		pause_icon.anchor_left = 0.25
		pause_icon.anchor_top = 0.19
		pause_icon.anchor_right = 0.75
		pause_icon.anchor_bottom = 0.73
		pause_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pause_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_levels_button.add_child(pause_icon)

	_levels_stage_label = Label.new()
	_levels_stage_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_levels_stage_label.text = "1-1"
	_levels_stage_label.anchor_left = 0.0
	_levels_stage_label.anchor_right = 1.0
	_levels_stage_label.anchor_top = 0.69
	_levels_stage_label.anchor_bottom = 0.97
	_levels_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(_levels_stage_label, 16, Color(1.0, 0.97, 0.84, 1.0), 4)
	_levels_button.add_child(_levels_stage_label)


func _build_toast_overlay() -> void:
	var toast_holder: CenterContainer = CenterContainer.new()
	toast_holder.name = "ToastHolder"
	toast_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_holder.anchor_left = 0.0
	toast_holder.anchor_top = 0.0
	toast_holder.anchor_right = 1.0
	toast_holder.anchor_bottom = 0.0
	toast_holder.offset_left = 220.0
	toast_holder.offset_top = 58.0
	toast_holder.offset_right = -694.0
	toast_holder.offset_bottom = 112.0
	_safe_area_root.add_child(toast_holder)

	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastPanel"
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.visible = false
	_toast_panel.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(Color(0.14, 0.11, 0.04, 0.94), UiTheme.GOLD_BRIGHT, 3, 14, 6, 20, 7)
	)
	toast_holder.add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.name = "ToastLabel"
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(_toast_label, 20, UiTheme.GOLD_BRIGHT, 3)
	_toast_panel.add_child(_toast_label)


func _build_bottom_right_wave_bar() -> void:
	# Authentic sculpted mossy-stone PvZ2 right-to-left Wave Progress Bar (strictly right of Col 8 X=1638!)
	var wave_tex: Texture2D = UiTheme.load_ui_texture("hud_wave_bar")
	_wave_panel = PanelContainer.new()
	_wave_panel.name = "WaveProgressPanel"
	_wave_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_panel.anchor_left = 1.0
	_wave_panel.anchor_top = 1.0
	_wave_panel.anchor_right = 1.0
	_wave_panel.anchor_bottom = 1.0
	_wave_panel.offset_left = -274.0
	_wave_panel.offset_top = -94.0
	_wave_panel.offset_right = -10.0
	_wave_panel.offset_bottom = -10.0
	if wave_tex != null:
		_wave_panel.add_theme_stylebox_override(&"panel", UiTheme.make_empty_stylebox(0, 0))
	else:
		_wave_panel.add_theme_stylebox_override(
			&"panel",
			UiTheme.make_panel_style(Color(0.09, 0.21, 0.14, 0.94), Color(0.50, 0.86, 0.36, 1.0), 3, 14, 6, 12, 7)
		)
	_safe_area_root.add_child(_wave_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_theme_constant_override(&"separation", 2)
	_wave_panel.add_child(vbox)

	var track_holder: Control = Control.new()
	track_holder.name = "TrackHolder"
	track_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_holder.custom_minimum_size = Vector2(262.0, 58.0)
	vbox.add_child(track_holder)

	if wave_tex != null:
		var stone_frame: TextureRect = TextureRect.new()
		stone_frame.name = "WaveStoneFrame"
		stone_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stone_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
		stone_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		stone_frame.stretch_mode = TextureRect.STRETCH_SCALE
		stone_frame.texture = wave_tex
		track_holder.add_child(stone_frame)
	else:
		var track_bg: Panel = Panel.new()
		track_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		track_bg.anchor_left = 0.08
		track_bg.anchor_top = 0.42
		track_bg.anchor_right = 0.92
		track_bg.anchor_bottom = 0.78
		track_bg.add_theme_stylebox_override(
			&"panel",
			UiTheme.make_panel_style(Color(0.20, 0.21, 0.19, 1.0), Color(0.58, 0.78, 0.42, 0.9), 2, 9, 0, 0, 0)
		)
		track_holder.add_child(track_bg)

	# Inner trough container matching the carved stone recess of hud_wave_bar.png
	var trough_zone: Control = Control.new()
	trough_zone.name = "TroughZone"
	trough_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trough_zone.anchor_left = 0.11
	trough_zone.anchor_top = 0.47
	trough_zone.anchor_right = 0.89
	trough_zone.anchor_bottom = 0.72
	track_holder.add_child(trough_zone)

	# Right-to-left glowing lime fill bar (anchor_right=1.0, anchor_left moves 1.0 -> 0.0)
	_wave_fill = ColorRect.new()
	_wave_fill.name = "WaveFill"
	_wave_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_fill.anchor_left = 1.0
	_wave_fill.anchor_top = 0.0
	_wave_fill.anchor_right = 1.0
	_wave_fill.anchor_bottom = 1.0
	_wave_fill.color = Color(0.38, 0.92, 0.26, 1.0)
	trough_zone.add_child(_wave_fill)

	var fill_gloss: ColorRect = ColorRect.new()
	fill_gloss.name = "FillGloss"
	fill_gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill_gloss.anchor_left = 0.0
	fill_gloss.anchor_top = 0.0
	fill_gloss.anchor_right = 1.0
	fill_gloss.anchor_bottom = 0.42
	fill_gloss.color = Color(0.92, 1.0, 0.74, 0.50)
	_wave_fill.add_child(fill_gloss)

	_flag_markers_layer = Control.new()
	_flag_markers_layer.name = "FlagMarkersLayer"
	_flag_markers_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flag_markers_layer.anchor_left = 0.11
	_flag_markers_layer.anchor_top = 0.0
	_flag_markers_layer.anchor_right = 0.89
	_flag_markers_layer.anchor_bottom = 1.0
	track_holder.add_child(_flag_markers_layer)

	var head_track_layer: Control = Control.new()
	head_track_layer.name = "ZombieHeadTrackLayer"
	head_track_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head_track_layer.anchor_left = 0.11
	head_track_layer.anchor_top = 0.0
	head_track_layer.anchor_right = 0.89
	head_track_layer.anchor_bottom = 1.0
	track_holder.add_child(head_track_layer)

	# Moving Zombie Head riding the left-marching leading edge of the PvZ2 bar
	_wave_zombie_head = TextureRect.new()
	_wave_zombie_head.name = "WaveZombieHead"
	_wave_zombie_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_zombie_head.texture = UiTheme.get_ui_icon("zombie_head", 64)
	_wave_zombie_head.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_wave_zombie_head.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_wave_zombie_head.anchor_left = 0.97
	_wave_zombie_head.anchor_right = 0.97
	_wave_zombie_head.anchor_top = 0.56
	_wave_zombie_head.anchor_bottom = 0.56
	_wave_zombie_head.offset_left = -24.0
	_wave_zombie_head.offset_top = -26.0
	_wave_zombie_head.offset_right = 24.0
	_wave_zombie_head.offset_bottom = 22.0
	head_track_layer.add_child(_wave_zombie_head)

	var footer: HBoxContainer = HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override(&"separation", 8)
	vbox.add_child(footer)

	_wave_label = Label.new()
	_wave_label.name = "WaveLabel"
	_wave_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_label.text = "Wave 0 / 10"
	UiTheme.style_label(_wave_label, 15, Color(1.0, 0.98, 0.88, 1.0), 4)
	footer.add_child(_wave_label)

	_wave_status_label = Label.new()
	_wave_status_label.name = "WaveStatusLabel"
	_wave_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_status_label.text = ""
	_wave_status_label.visible = false
	UiTheme.style_label(_wave_status_label, 13, UiTheme.GOLD_BRIGHT, 3)
	footer.add_child(_wave_status_label)


func _build_drag_ghost() -> void:
	_drag_ghost_panel = PanelContainer.new()
	_drag_ghost_panel.name = "DragGhostPanel"
	_drag_ghost_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_ghost_panel.visible = false
	_drag_ghost_panel.custom_minimum_size = Vector2(104.0, 104.0)
	_drag_ghost_panel.size = Vector2(104.0, 104.0)
	_drag_ghost_panel.pivot_offset = Vector2(52.0, 52.0)
	_drag_ghost_panel.modulate = Color(1.0, 1.0, 1.0, 0.90)
	_drag_ghost_panel.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(Color(0.10, 0.24, 0.14, 0.56), UiTheme.GOLD_BRIGHT, 3, 52, 8, 8, 8)
	)
	add_child(_drag_ghost_panel)

	_drag_ghost_icon = TextureRect.new()
	_drag_ghost_icon.name = "DragGhostIcon"
	_drag_ghost_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_ghost_icon.custom_minimum_size = Vector2(86.0, 86.0)
	_drag_ghost_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_drag_ghost_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_drag_ghost_panel.add_child(_drag_ghost_icon)


func _show_drag_ghost(tex: Texture2D, pointer_index: int, viewport_pos: Vector2, accent_border: Color) -> void:
	if _drag_ghost_panel == null or _drag_ghost_icon == null:
		return
	_drag_ghost_active = true
	_drag_ghost_pointer_index = pointer_index
	_drag_ghost_icon.texture = tex
	_drag_ghost_panel.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(Color(0.10, 0.24, 0.14, 0.56), accent_border, 3, 52, 8, 8, 8)
	)
	_drag_ghost_panel.visible = true
	_update_drag_ghost_position(pointer_index, viewport_pos)


func _update_drag_ghost_position(pointer_index: int, viewport_pos: Vector2) -> void:
	if not _drag_ghost_active or pointer_index != _drag_ghost_pointer_index or _drag_ghost_panel == null or not viewport_pos.is_finite():
		return
	var local_pos: Vector2 = viewport_pos
	var xform: Transform2D = get_global_transform_with_canvas()
	if xform.is_finite() and not is_zero_approx(xform.determinant()):
		local_pos = xform.affine_inverse() * viewport_pos
	var lift_y: float = -72.0 if pointer_index >= 0 else 0.0
	_drag_ghost_panel.position = local_pos + Vector2(-52.0, -52.0 + lift_y)


func _hide_drag_ghost(pointer_index: int = -99) -> void:
	if pointer_index != -99 and _drag_ghost_active and pointer_index != _drag_ghost_pointer_index:
		return
	_drag_ghost_active = false
	_drag_ghost_pointer_index = -99
	if _drag_ghost_panel != null:
		_drag_ghost_panel.visible = false


func _build_banner_overlay() -> void:
	_banner_overlay = get_node_or_null("BannerOverlay") as Control
	if _banner_overlay == null:
		_banner_overlay = Control.new()
		_banner_overlay.name = "BannerOverlay"
		_banner_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(_banner_overlay)
	_banner_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Center directly inside BannerOverlay (not CenterContainer) so Container layout never resets banner rotation/scale!
	_banner_panel = PanelContainer.new()
	_banner_panel.name = "CenterBannerPanel"
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_panel.anchor_left = 0.5
	_banner_panel.anchor_top = 0.5
	_banner_panel.anchor_right = 0.5
	_banner_panel.anchor_bottom = 0.5
	_banner_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_banner_panel.visible = false
	_banner_overlay.add_child(_banner_panel)

	_banner_label = Label.new()
	_banner_label.name = "CenterBannerLabel"
	_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(_banner_label, 52, Color(1.0, 0.22, 0.18, 1.0), 10, Color(0.08, 0.02, 0.02, 0.96))
	_banner_panel.add_child(_banner_label)

	# Subtle bottom skip-hint pill during intro zombie pan
	var hint_holder: CenterContainer = CenterContainer.new()
	hint_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_holder.anchor_left = 0.0
	hint_holder.anchor_top = 1.0
	hint_holder.anchor_right = 1.0
	hint_holder.anchor_bottom = 1.0
	hint_holder.offset_top = -86.0
	hint_holder.offset_bottom = -34.0
	_banner_overlay.add_child(hint_holder)

	_intro_hint_panel = PanelContainer.new()
	_intro_hint_panel.name = "IntroHintPanel"
	_intro_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro_hint_panel.visible = false
	_intro_hint_panel.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(Color(0.08, 0.13, 0.09, 0.84), UiTheme.GOLD_TRIM, 2, 14, 4, 20, 6)
	)
	hint_holder.add_child(_intro_hint_panel)

	var hint_lbl: Label = Label.new()
	hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_lbl.text = "Zombies are gathering on the street... (Click or Tap to skip)"
	UiTheme.style_label(hint_lbl, 18, UiTheme.PARCHMENT_CARD, 2)
	_intro_hint_panel.add_child(hint_lbl)


func _build_modal_overlay() -> void:
	_modal_overlay = get_node_or_null("ModalOverlay") as Control
	if _modal_overlay == null:
		_modal_overlay = Control.new()
		_modal_overlay.name = "ModalOverlay"
		_modal_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(_modal_overlay)
	_modal_overlay.visible = false
	_modal_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_overlay.process_mode = Node.PROCESS_MODE_ALWAYS

	var dim: ColorRect = ColorRect.new()
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.04, 0.06, 0.05, 0.74)
	_modal_overlay.add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_overlay.add_child(center)

	_modal_panel = PanelContainer.new()
	_modal_panel.name = "EndMatchModalPanel"
	_modal_panel.custom_minimum_size = Vector2(700.0, 380.0)
	_modal_panel.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(UiTheme.WOOD_DARK, UiTheme.GOLD_BRIGHT, 5, 22, 12, 32, 28)
	)
	center.add_child(_modal_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override(&"separation", 18)
	_modal_panel.add_child(vbox)

	_modal_title_label = Label.new()
	_modal_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(_modal_title_label, 48, UiTheme.GOLD_BRIGHT, 6)
	vbox.add_child(_modal_title_label)

	_modal_subtitle_label = Label.new()
	_modal_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_modal_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiTheme.style_label(_modal_subtitle_label, 22, UiTheme.PARCHMENT_CARD, 2)
	vbox.add_child(_modal_subtitle_label)

	_modal_unlocks_row = HBoxContainer.new()
	_modal_unlocks_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_modal_unlocks_row.add_theme_constant_override(&"separation", 12)
	vbox.add_child(_modal_unlocks_row)

	_modal_buttons_row = HBoxContainer.new()
	_modal_buttons_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_modal_buttons_row.add_theme_constant_override(&"separation", 16)
	vbox.add_child(_modal_buttons_row)


func _make_action_button(node_name: String, min_size: Vector2) -> Button:
	var btn: Button = Button.new()
	btn.name = node_name
	btn.custom_minimum_size = min_size
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.focus_mode = Control.FOCUS_NONE
	return btn


func _make_button_vbox(parent_btn: Button) -> VBoxContainer:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override(&"separation", 2)
	parent_btn.add_child(vbox)
	return vbox


# ------------------------------------------------------------------------------
# Dynamic Population
# ------------------------------------------------------------------------------

func _rebuild_seed_packets(level_data: LevelData) -> void:
	if _seed_column == null:
		return
	for existing: SeedPacket in _seed_packets:
		if is_instance_valid(existing):
			existing.cancel_active_drag()
			_seed_column.remove_child(existing)
			existing.queue_free()
	_seed_packets.clear()
	_packets_by_id.clear()

	var deck_ids: Array[String] = []
	if level_data != null and not level_data.unlocked_plants.is_empty():
		for pid: String in level_data.unlocked_plants:
			if UiTheme.reg_has_plant(self, pid) and not deck_ids.has(pid):
				deck_ids.append(pid)
	if deck_ids.is_empty():
		var base_plants: Array[PlantData] = UiTheme.reg_get_base_plants(self)
		for p: PlantData in base_plants:
			deck_ids.append(p.id)

	for pid: String in deck_ids:
		var pdata: PlantData = UiTheme.reg_get_plant(self, pid)
		if pdata == null:
			continue
		var packet_node: Node = SEED_PACKET_SCENE.instantiate()
		var packet: SeedPacket = packet_node as SeedPacket
		if packet == null:
			packet_node.free()
			continue
		_seed_column.add_child(packet)
		packet.setup(pdata, _current_sun)
		packet.set_input_blocked(_intro_blocking)
		_seed_packets.append(packet)
		_packets_by_id[pid] = packet
	_reflow_seed_rail()


func _reflow_seed_rail(override_safe_h: float = -1.0) -> void:
	if _seed_packets.is_empty():
		return
	var safe_h: float = override_safe_h if override_safe_h > 100.0 else 1080.0
	if override_safe_h <= 100.0 and _safe_area_root != null and _safe_area_root.size.y > 100.0:
		safe_h = _safe_area_root.size.y
	var available_h: float = maxf(132.0, safe_h - 88.0 - 138.0 - 4.0)
	var count: int = _seed_packets.size()
	var card_h: float = clampf(floorf((available_h - float(count - 1) * 5.0) / float(count)), 122.0, 132.0)
	for pkt: SeedPacket in _seed_packets:
		if is_instance_valid(pkt):
			pkt.set_card_height(card_h)
	if _seed_column != null:
		var total_h: float = float(count) * card_h + float(maxi(0, count - 1)) * 5.0
		_seed_column.alignment = BoxContainer.ALIGNMENT_BEGIN if total_h > available_h else BoxContainer.ALIGNMENT_CENTER


func _rebuild_wave_bar(level_data: LevelData) -> void:
	_flag_wave_indices.clear()
	if _flag_markers_layer != null:
		for child: Node in _flag_markers_layer.get_children():
			_flag_markers_layer.remove_child(child)
			child.queue_free()
	_flag_markers.clear()

	if level_data != null:
		_total_waves = maxi(1, level_data.wave_count)
		for wave: WaveData in level_data.spawn_timeline:
			if wave != null and wave.is_flag_wave:
				_flag_wave_indices.append(wave.wave_index)
	else:
		_total_waves = 10

	if _flag_markers_layer != null:
		for flag_wave: int in _flag_wave_indices:
			# Right-to-left PvZ2 march: wave 1 starts at right (1.0), final wave reaches left (0.0)
			var progress_pos: float = clampf(float(flag_wave) / float(_total_waves), 0.0, 1.0)
			var rtl_anchor: float = clampf(1.0 - progress_pos, 0.04, 0.96)
			var flag_icon: TextureRect = TextureRect.new()
			flag_icon.name = "FlagMarkerW%d" % flag_wave
			flag_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			flag_icon.texture = UiTheme.get_flag_icon(32, false)
			flag_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			flag_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			flag_icon.anchor_left = rtl_anchor
			flag_icon.anchor_right = rtl_anchor
			flag_icon.anchor_top = 0.0
			flag_icon.anchor_bottom = 0.0
			flag_icon.offset_left = -16.0
			flag_icon.offset_right = 16.0
			flag_icon.offset_top = -8.0
			flag_icon.offset_bottom = 26.0
			_flag_markers_layer.add_child(flag_icon)
			_flag_markers.append(flag_icon)

	_apply_wave_progress(0, _total_waves, 0.0)
	if _wave_status_label != null:
		_wave_status_label.text = ""
		_wave_status_label.visible = false


func _apply_wave_progress(current_wave: int, total_waves: int, ratio: float) -> void:
	_current_wave = maxi(0, current_wave)
	if total_waves > 0:
		_total_waves = total_waves
	var clamped: float = clampf(ratio, 0.0, 1.0)
	var rtl_edge: float = 1.0 - clamped
	if _wave_label != null:
		_wave_label.text = "Wave %d / %d" % [_current_wave, _total_waves]
	if _wave_fill != null:
		_wave_fill.anchor_left = rtl_edge
		_wave_fill.anchor_right = 1.0
		_wave_fill.color = Color(0.36, 0.88, 0.30, 1.0).lerp(Color(0.96, 0.42, 0.16, 1.0), clamped)
	if _wave_zombie_head != null:
		var head_anchor: float = clampf(rtl_edge, 0.03, 0.97)
		_wave_zombie_head.anchor_left = head_anchor
		_wave_zombie_head.anchor_right = head_anchor

	for i: int in range(mini(_flag_wave_indices.size(), _flag_markers.size())):
		var flag_wave: int = _flag_wave_indices[i]
		var marker: TextureRect = _flag_markers[i]
		if is_instance_valid(marker):
			var reached: bool = _current_wave >= flag_wave
			marker.texture = UiTheme.get_flag_icon(32, reached)
			marker.offset_top = -18.0 if reached else -8.0
			marker.offset_bottom = 16.0 if reached else 26.0


func _update_sun_display(new_total: int, delta: int, animate: bool) -> void:
	_current_sun = maxi(0, new_total)
	if _sun_value_label != null:
		_sun_value_label.text = str(_current_sun)
	for pkt: SeedPacket in _seed_packets:
		if is_instance_valid(pkt):
			pkt.update_sun(_current_sun)

	if not animate or not is_inside_tree() or delta == 0:
		return

	if _sun_card != null and delta > 0:
		if _sun_pop_tween != null and _sun_pop_tween.is_valid():
			_sun_pop_tween.kill()
		_sun_card.scale = Vector2.ONE
		_sun_pop_tween = create_tween()
		_sun_pop_tween.set_trans(Tween.TRANS_BACK)
		_sun_pop_tween.set_ease(Tween.EASE_OUT)
		_sun_pop_tween.tween_property(_sun_card, ^"scale", Vector2(1.12, 1.12), 0.10)
		_sun_pop_tween.tween_property(_sun_card, ^"scale", Vector2.ONE, 0.16)

	if _sun_delta_label != null:
		if _sun_delta_tween != null and _sun_delta_tween.is_valid():
			_sun_delta_tween.kill()
		_sun_delta_label.text = ("+%d" % delta) if delta > 0 else str(delta)
		_sun_delta_label.add_theme_color_override(
			&"font_color",
			UiTheme.GOLD_BRIGHT if delta > 0 else Color(1.0, 0.52, 0.44, 1.0)
		)
		_sun_delta_label.visible = true
		_sun_delta_label.modulate = Color(1.0, 1.0, 1.0, 1.0)
		_sun_delta_tween = create_tween()
		_sun_delta_tween.tween_interval(0.45)
		_sun_delta_tween.tween_property(_sun_delta_label, ^"modulate:a", 0.0, 0.35)
		_sun_delta_tween.tween_callback(func() -> void:
			if is_instance_valid(_sun_delta_label):
				_sun_delta_label.visible = false
		)


func _refresh_shovel_style() -> void:
	if _shovel_button == null:
		return
	if _shovel_active:
		if _btn_tex_gold != null:
			UiTheme.style_textured_button(_shovel_button, _btn_tex_gold, Color(1.08, 1.06, 1.0, 1.0))
		else:
			UiTheme.style_button(_shovel_button, UiTheme.AMBER_MAIN, Color(1.0, 0.96, 0.45, 1.0), Color.WHITE, 16, 15)
		if _shovel_icon_rect != null:
			_shovel_icon_rect.rotation = -0.22
			_shovel_icon_rect.scale = Vector2(1.12, 1.12)
		if _shovel_status_label != null:
			_shovel_status_label.text = "DIG!"
	else:
		if _btn_tex_wood != null:
			UiTheme.style_textured_button(_shovel_button, _btn_tex_wood)
		else:
			UiTheme.style_button(_shovel_button, Color(0.28, 0.25, 0.22, 0.95), UiTheme.GOLD_TRIM, Color.WHITE, 16, 15)
		if _shovel_icon_rect != null:
			_shovel_icon_rect.rotation = 0.0
			_shovel_icon_rect.scale = Vector2.ONE
		if _shovel_status_label != null:
			_shovel_status_label.text = ""


func _refresh_speed_style() -> void:
	if _speed_button == null:
		return
	var is_fast: bool = _speed_multiplier > 1.5
	if is_fast:
		if _btn_tex_gold != null:
			UiTheme.style_textured_button(_speed_button, _btn_tex_gold, Color(1.06, 1.04, 1.0, 1.0))
		else:
			UiTheme.style_button(_speed_button, UiTheme.AMBER_MAIN, UiTheme.GOLD_BRIGHT, Color.WHITE, 16, 18)
		if _speed_icon_rect != null:
			_speed_icon_rect.modulate = Color(1.08, 1.06, 0.92, 1.0)
		if _speed_value_label != null:
			_speed_value_label.text = "2x"
			UiTheme.style_label(_speed_value_label, 19, Color(1.0, 0.98, 0.62, 1.0), 4)
	else:
		if _btn_tex_green != null:
			UiTheme.style_textured_button(_speed_button, _btn_tex_green)
		else:
			UiTheme.style_button(_speed_button, UiTheme.EMERALD_MAIN, UiTheme.GOLD_TRIM, Color.WHITE, 16, 18)
		if _speed_icon_rect != null:
			_speed_icon_rect.modulate = Color(0.95, 1.0, 0.94, 0.92)
		if _speed_value_label != null:
			_speed_value_label.text = "1x"
			UiTheme.style_label(_speed_value_label, 18, Color(1.0, 0.98, 0.86, 1.0), 4)


func _refresh_mute_style() -> void:
	if _mute_button == null:
		return
	if _audio_muted:
		if _btn_tex_wood != null:
			UiTheme.style_textured_button(_mute_button, _btn_tex_wood, Color(0.96, 0.62, 0.58, 1.0))
		else:
			UiTheme.style_button(_mute_button, Color(0.42, 0.16, 0.16, 0.96), Color(1.0, 0.65, 0.58, 1.0), Color.WHITE, 16, 15)
		if _mute_icon_rect != null:
			_mute_icon_rect.modulate = Color(0.84, 0.76, 0.76, 0.72)
		if _mute_slash_rect != null:
			_mute_slash_rect.visible = true
		if _mute_status_label != null:
			_mute_status_label.text = "OFF"
	else:
		if _btn_tex_green != null:
			UiTheme.style_textured_button(_mute_button, _btn_tex_green)
		else:
			UiTheme.style_button(_mute_button, Color(0.16, 0.42, 0.30, 0.96), UiTheme.GOLD_TRIM, Color.WHITE, 16, 15)
		if _mute_icon_rect != null:
			_mute_icon_rect.modulate = Color.WHITE
		if _mute_slash_rect != null:
			_mute_slash_rect.visible = false
		if _mute_status_label != null:
			_mute_status_label.text = ""


func _refresh_almanac_badge() -> void:
	if _almanac_badge_label == null:
		return
	var total_recipes: int = UiTheme.reg_get_all_recipes(self).size()
	var discovered_count: int = UiTheme.reg_get_discovered_fusion_ids(self).size()
	_almanac_badge_label.text = "%d/%d" % [discovered_count, total_recipes]


func _hide_center_banner() -> void:
	_active_banner_kind = ""
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
		_banner_tween = null
	if _banner_panel != null:
		_banner_panel.visible = false
		_banner_panel.scale = Vector2.ONE
		_banner_panel.modulate = Color.WHITE


func _show_center_banner(
	text: String,
	text_color: Color,
	_bg_color: Color,
	hold_seconds: float = 2.1,
	font_size: int = 56,
	slam_from_scale: float = 1.65,
	auto_fade: bool = true,
	banner_kind: String = "wave"
) -> void:
	if _banner_panel == null or _banner_label == null:
		return
	_active_banner_kind = banner_kind
	_banner_label.text = text
	var display_size: int = maxi(font_size, 58)
	var outline_px: int = 16 if display_size >= 84 else 11
	var outline_col: Color = Color(0.18, 0.04, 0.02, 0.98) if banner_kind == "intro" else Color(0.12, 0.02, 0.02, 0.98)
	UiTheme.style_label(_banner_label, display_size, text_color, outline_px, outline_col, true)
	# Authentic floating PvZ2 comic lettering with ZERO dark rectangle card blocking the lawn!
	_banner_panel.add_theme_stylebox_override(&"panel", UiTheme.make_empty_stylebox(24, 10))
	_banner_panel.visible = true
	_banner_panel.modulate = Color.WHITE
	var min_sz: Vector2 = _banner_panel.get_combined_minimum_size()
	_banner_panel.size = min_sz
	_banner_panel.offset_left = -min_sz.x * 0.5
	_banner_panel.offset_right = min_sz.x * 0.5
	_banner_panel.offset_top = -min_sz.y * 0.5
	_banner_panel.offset_bottom = min_sz.y * 0.5
	_banner_panel.pivot_offset = min_sz * 0.5
	_banner_panel.rotation = -0.045 if banner_kind == "intro" else -0.024

	if not is_inside_tree():
		return
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_panel.scale = Vector2(slam_from_scale, slam_from_scale)
	_banner_tween = create_tween()
	_banner_tween.set_trans(Tween.TRANS_BACK)
	_banner_tween.set_ease(Tween.EASE_OUT)
	_banner_tween.tween_property(_banner_panel, ^"scale", Vector2(0.96, 1.04), 0.16)
	_banner_tween.tween_property(_banner_panel, ^"scale", Vector2.ONE, 0.10)
	if auto_fade:
		_banner_tween.tween_interval(hold_seconds)
		_banner_tween.set_trans(Tween.TRANS_QUAD)
		_banner_tween.tween_property(_banner_panel, ^"modulate:a", 0.0, 0.35)
		_banner_tween.tween_callback(func() -> void:
			if is_instance_valid(_banner_panel):
				_banner_panel.visible = false
				_banner_panel.rotation = 0.0
			_active_banner_kind = ""
		)


func _show_toast(message: String, accent_color: Color, hold_seconds: float = 2.4) -> void:
	if _toast_panel == null or _toast_label == null:
		return
	_toast_label.text = message
	_toast_label.add_theme_color_override(&"font_color", accent_color)
	_toast_panel.visible = true
	_toast_panel.modulate = Color.WHITE
	if not is_inside_tree():
		return
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(hold_seconds)
	_toast_tween.tween_property(_toast_panel, ^"modulate:a", 0.0, 0.35)
	_toast_tween.tween_callback(func() -> void:
		if is_instance_valid(_toast_panel):
			_toast_panel.visible = false
	)


# ------------------------------------------------------------------------------
# Victory & Defeat Modals
# ------------------------------------------------------------------------------

func _show_victory_modal(level_number: int, unlocked_plants: PackedStringArray) -> void:
	if _modal_overlay == null:
		return
	_clear_modal_dynamic_rows()
	var lvl: LevelData = UiTheme.reg_get_level(self, level_number)
	var lvl_name: String = lvl.display_name if (lvl != null and not lvl.display_name.is_empty()) else ("Level %d" % level_number)

	_modal_title_label.text = "VICTORY!"
	UiTheme.style_label(_modal_title_label, 52, UiTheme.GOLD_BRIGHT, 6)
	var disc_count: int = UiTheme.reg_get_discovered_fusion_ids(self).size()
	var total_recipes: int = UiTheme.reg_get_all_recipes(self).size()
	_modal_subtitle_label.text = "%s Cleared!\nFusions Discovered: %d / %d" % [lvl_name, disc_count, total_recipes]

	for i: int in range(mini(unlocked_plants.size(), 5)):
		var pid: String = unlocked_plants[i]
		var badge: PanelContainer = PanelContainer.new()
		badge.add_theme_stylebox_override(
			&"panel",
			UiTheme.make_panel_style(UiTheme.PARCHMENT_CARD, UiTheme.GOLD_TRIM, 2, 10, 2, 6, 6)
		)
		var icon: TextureRect = TextureRect.new()
		icon.texture = UiTheme.get_plant_icon(pid, 56)
		icon.custom_minimum_size = Vector2(52.0, 52.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge.add_child(icon)
		_modal_unlocks_row.add_child(badge)

	var next_level_num: int = level_number + 1
	if UiTheme.reg_get_level(self, next_level_num) != null:
		var next_btn: Button = _make_modal_button("Next Level", UiTheme.EMERALD_MAIN)
		next_btn.pressed.connect(func() -> void:
			_hide_modal()
			UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
			UiTheme.emit_bus1(self, &"level_start_requested", next_level_num)
		)
		_modal_buttons_row.add_child(next_btn)

	var replay_btn: Button = _make_modal_button("Replay", UiTheme.AMBER_MAIN)
	replay_btn.pressed.connect(func() -> void:
		_hide_modal()
		UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
		UiTheme.emit_bus0(self, &"level_retry_requested")
	)
	_modal_buttons_row.add_child(replay_btn)

	var levels_btn: Button = _make_modal_button("Levels", Color(0.24, 0.36, 0.48, 1.0))
	levels_btn.pressed.connect(func() -> void:
		_hide_modal()
		UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
		UiTheme.emit_bus0(self, &"level_select_requested")
	)
	_modal_buttons_row.add_child(levels_btn)

	_modal_overlay.visible = true


func _show_defeat_modal(level_number: int, breached_lane: int) -> void:
	if _modal_overlay == null:
		return
	_clear_modal_dynamic_rows()
	var lvl: LevelData = UiTheme.reg_get_level(self, level_number)
	var lvl_name: String = lvl.display_name if (lvl != null and not lvl.display_name.is_empty()) else ("Level %d" % level_number)

	_modal_title_label.text = "THE ZOMBIES ATE YOUR BRAINS!"
	UiTheme.style_label(_modal_title_label, 38, Color(1.0, 0.32, 0.28, 1.0), 6)
	var lane_text: String = "Lane %d was breached." % (breached_lane + 1) if breached_lane >= 0 else "Your home defenses fell."
	_modal_subtitle_label.text = "%s\n%s Try fusing defensive & explosive hybrids!" % [lvl_name, lane_text]

	var retry_btn: Button = _make_modal_button("Retry Level", UiTheme.CRIMSON_MAIN)
	retry_btn.pressed.connect(func() -> void:
		_hide_modal()
		UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
		UiTheme.emit_bus0(self, &"level_retry_requested")
	)
	_modal_buttons_row.add_child(retry_btn)

	var levels_btn: Button = _make_modal_button("Levels", Color(0.24, 0.36, 0.48, 1.0))
	levels_btn.pressed.connect(func() -> void:
		_hide_modal()
		UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
		UiTheme.emit_bus0(self, &"level_select_requested")
	)
	_modal_buttons_row.add_child(levels_btn)

	_modal_overlay.visible = true


func _make_modal_button(label_text: String, color: Color) -> Button:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(190.0, 72.0)
	btn.focus_mode = Control.FOCUS_NONE
	UiTheme.style_button(btn, color, UiTheme.GOLD_BRIGHT, Color.WHITE, 14, 24)
	return btn


func _clear_modal_dynamic_rows() -> void:
	if _modal_unlocks_row != null:
		for child: Node in _modal_unlocks_row.get_children():
			_modal_unlocks_row.remove_child(child)
			child.queue_free()
	if _modal_buttons_row != null:
		for child: Node in _modal_buttons_row.get_children():
			_modal_buttons_row.remove_child(child)
			child.queue_free()


func _hide_modal() -> void:
	if _modal_overlay != null:
		_modal_overlay.visible = false


# ------------------------------------------------------------------------------
# Top-Right Utility Button Handlers
# ------------------------------------------------------------------------------

func _on_shovel_button_pressed() -> void:
	if _is_gameplay_input_blocked():
		return
	var next_active: bool = not _shovel_active
	if next_active:
		_cancel_all_seed_packet_gestures()
		if not _selected_plant_id.is_empty():
			_clear_packet_selection_visuals()
			UiTheme.emit_bus0(self, &"seed_selection_cleared")
		if _plant_food_selected:
			_plant_food_selected = false
			if _plant_food_tray != null:
				_plant_food_tray.set_selected(false)
			UiTheme.emit_bus1(self, &"plant_food_selected", false)
	UiTheme.emit_bus1(self, &"shovel_toggled", next_active)
	UiTheme.emit_bus1(self, &"sfx_requested", "shovel" if next_active else "ui_cancel")


func _on_speed_button_pressed() -> void:
	if _is_gameplay_input_blocked():
		return
	var next_speed: float = 1.0 if _speed_multiplier > 1.5 else 2.0
	_speed_multiplier = next_speed
	Engine.time_scale = next_speed
	_refresh_speed_style()
	UiTheme.emit_bus1(self, &"game_speed_changed", next_speed)
	UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")


func _on_mute_button_pressed() -> void:
	_audio_muted = not _audio_muted
	_refresh_mute_style()
	UiTheme.emit_bus1(self, &"audio_mute_toggled", _audio_muted)
	if not _audio_muted:
		UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")


func _on_almanac_button_pressed() -> void:
	_cancel_all_seed_packet_gestures()
	reset_speed_to_normal()
	UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
	UiTheme.emit_bus2(self, &"almanac_open_requested", "fusions", "")


func _on_levels_button_pressed() -> void:
	_cancel_all_seed_packet_gestures()
	reset_speed_to_normal()
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			tree.paused = true
	UiTheme.emit_bus1(self, &"pause_toggled", true)
	UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
	UiTheme.emit_bus0(self, &"level_select_requested")


func _on_viewport_resized() -> void:
	_reflow_seed_rail()
	call_deferred(&"publish_hud_targets")


# ------------------------------------------------------------------------------
# EventBus Connections & Handlers
# ------------------------------------------------------------------------------

func _connect_event_bus() -> void:
	if _signals_connected:
		return
	var bus: Node = UiTheme.get_event_bus(self)
	if bus == null:
		return
	_signals_connected = true
	bus.connect(&"sun_changed", _on_sun_changed)
	bus.connect(&"plant_food_changed", _on_plant_food_changed)
	bus.connect(&"plant_food_selected", _on_plant_food_selected)
	bus.connect(&"plant_food_drag_started", _on_plant_food_drag_started)
	bus.connect(&"plant_food_drag_moved", _on_plant_food_drag_moved)
	bus.connect(&"plant_food_drag_ended", _on_plant_food_drag_ended)
	bus.connect(&"plant_food_activated", _on_plant_food_activated)
	bus.connect(&"seed_selected", _on_seed_selected)
	bus.connect(&"seed_selection_cleared", _on_seed_selection_cleared)
	bus.connect(&"seed_drag_started", _on_seed_drag_started)
	bus.connect(&"seed_drag_moved", _on_seed_drag_moved)
	bus.connect(&"seed_drag_ended", _on_seed_drag_ended)
	bus.connect(&"seed_cooldown_updated", _on_seed_cooldown_updated)
	bus.connect(&"shovel_toggled", _on_shovel_toggled)
	bus.connect(&"level_loaded", _on_level_loaded)
	bus.connect(&"level_intro_stage_changed", _on_level_intro_stage_changed)
	bus.connect(&"wave_started", _on_wave_started)
	bus.connect(&"wave_progress_changed", _on_wave_progress_changed)
	bus.connect(&"huge_wave_approaching", _on_huge_wave_approaching)
	bus.connect(&"final_wave_approaching", _on_final_wave_approaching)
	bus.connect(&"level_completed", _on_level_completed)
	bus.connect(&"level_failed", _on_level_failed)
	bus.connect(&"fusion_discovered", _on_fusion_discovered)
	bus.connect(&"fusion_rejected", _on_fusion_rejected)
	bus.connect(&"catalog_reloaded", _on_catalog_reloaded)
	bus.connect(&"almanac_open_requested", _on_almanac_open_requested)
	bus.connect(&"level_select_requested", _on_level_select_requested)
	bus.connect(&"pause_toggled", _on_pause_toggled)


func _disconnect_event_bus() -> void:
	if not _signals_connected:
		return
	_signals_connected = false
	var bus: Node = UiTheme.get_event_bus(self)
	if bus == null:
		return
	_safe_disconnect(bus, &"sun_changed", _on_sun_changed)
	_safe_disconnect(bus, &"plant_food_changed", _on_plant_food_changed)
	_safe_disconnect(bus, &"plant_food_selected", _on_plant_food_selected)
	_safe_disconnect(bus, &"plant_food_drag_started", _on_plant_food_drag_started)
	_safe_disconnect(bus, &"plant_food_drag_moved", _on_plant_food_drag_moved)
	_safe_disconnect(bus, &"plant_food_drag_ended", _on_plant_food_drag_ended)
	_safe_disconnect(bus, &"plant_food_activated", _on_plant_food_activated)
	_safe_disconnect(bus, &"seed_selected", _on_seed_selected)
	_safe_disconnect(bus, &"seed_selection_cleared", _on_seed_selection_cleared)
	_safe_disconnect(bus, &"seed_drag_started", _on_seed_drag_started)
	_safe_disconnect(bus, &"seed_drag_moved", _on_seed_drag_moved)
	_safe_disconnect(bus, &"seed_drag_ended", _on_seed_drag_ended)
	_safe_disconnect(bus, &"seed_cooldown_updated", _on_seed_cooldown_updated)
	_safe_disconnect(bus, &"shovel_toggled", _on_shovel_toggled)
	_safe_disconnect(bus, &"level_loaded", _on_level_loaded)
	_safe_disconnect(bus, &"level_intro_stage_changed", _on_level_intro_stage_changed)
	_safe_disconnect(bus, &"wave_started", _on_wave_started)
	_safe_disconnect(bus, &"wave_progress_changed", _on_wave_progress_changed)
	_safe_disconnect(bus, &"huge_wave_approaching", _on_huge_wave_approaching)
	_safe_disconnect(bus, &"final_wave_approaching", _on_final_wave_approaching)
	_safe_disconnect(bus, &"level_completed", _on_level_completed)
	_safe_disconnect(bus, &"level_failed", _on_level_failed)
	_safe_disconnect(bus, &"fusion_discovered", _on_fusion_discovered)
	_safe_disconnect(bus, &"fusion_rejected", _on_fusion_rejected)
	_safe_disconnect(bus, &"catalog_reloaded", _on_catalog_reloaded)
	_safe_disconnect(bus, &"almanac_open_requested", _on_almanac_open_requested)
	_safe_disconnect(bus, &"level_select_requested", _on_level_select_requested)
	_safe_disconnect(bus, &"pause_toggled", _on_pause_toggled)


func _safe_disconnect(bus: Node, sig: StringName, cb: Callable) -> void:
	if bus.is_connected(sig, cb):
		bus.disconnect(sig, cb)


func _clear_packet_selection_visuals() -> void:
	_selected_plant_id = ""
	for pkt: SeedPacket in _seed_packets:
		if is_instance_valid(pkt):
			pkt.set_selected(false)


func _on_sun_changed(new_total: int, delta: int) -> void:
	_update_sun_display(new_total, delta, true)


func _on_plant_food_changed(current_count: int, max_count: int) -> void:
	if _plant_food_tray != null:
		_plant_food_tray.set_plant_food_count(current_count, max_count, true)
	if current_count <= 0:
		_plant_food_selected = false


func _on_plant_food_selected(is_active: bool) -> void:
	if is_active and _intro_blocking:
		return
	_plant_food_selected = is_active
	if _plant_food_tray != null:
		_plant_food_tray.set_selected(is_active)
	if is_active:
		_cancel_seed_packet_gestures_only()
		if not _selected_plant_id.is_empty():
			_clear_packet_selection_visuals()
			UiTheme.emit_bus0(self, &"seed_selection_cleared")
		if _shovel_active:
			_shovel_active = false
			_refresh_shovel_style()
			UiTheme.emit_bus1(self, &"shovel_toggled", false)


func _on_plant_food_drag_started(pointer_index: int, viewport_position: Vector2) -> void:
	_cancel_seed_packet_gestures_only()
	if not _selected_plant_id.is_empty():
		_clear_packet_selection_visuals()
		UiTheme.emit_bus0(self, &"seed_selection_cleared")
	if _shovel_active:
		_shovel_active = false
		_refresh_shovel_style()
		UiTheme.emit_bus1(self, &"shovel_toggled", false)
	_show_drag_ghost(UiTheme.get_ui_icon("plant_food", 96), pointer_index, viewport_position, Color(0.45, 1.0, 0.35, 1.0))


func _on_plant_food_drag_moved(pointer_index: int, viewport_position: Vector2) -> void:
	_update_drag_ghost_position(pointer_index, viewport_position)


func _on_plant_food_drag_ended(pointer_index: int, _viewport_position: Vector2, _cancelled: bool) -> void:
	_hide_drag_ghost(pointer_index)


func _on_plant_food_activated(_entity_id: int, plant_id: String, _lane: int, _col: int) -> void:
	_plant_food_selected = false
	if _plant_food_tray != null:
		_plant_food_tray.set_selected(false)
		_plant_food_tray.play_activated_flash()
	var pdata: PlantData = UiTheme.reg_get_plant(self, plant_id)
	var pname: String = pdata.display_name if pdata != null else UiTheme.format_identifier(plant_id)
	_show_toast("PLANT FOOD SUPER: %s!" % pname, Color(0.60, 1.0, 0.45, 1.0), 1.8)


func _on_seed_selected(plant_id: String) -> void:
	if _intro_blocking:
		return
	_selected_plant_id = plant_id
	for pkt: SeedPacket in _seed_packets:
		if is_instance_valid(pkt):
			pkt.set_selected(pkt.get_plant_id() == plant_id)
	if _plant_food_tray != null and is_instance_valid(_plant_food_tray):
		_plant_food_tray.cancel_active_drag()
	if _shovel_active:
		_shovel_active = false
		_refresh_shovel_style()
		UiTheme.emit_bus1(self, &"shovel_toggled", false)
	if _plant_food_selected:
		_plant_food_selected = false
		if _plant_food_tray != null:
			_plant_food_tray.set_selected(false)
		UiTheme.emit_bus1(self, &"plant_food_selected", false)


func _on_seed_selection_cleared() -> void:
	_clear_packet_selection_visuals()


func _on_seed_drag_started(plant_id: String, pointer_index: int, viewport_position: Vector2) -> void:
	if _plant_food_tray != null and is_instance_valid(_plant_food_tray):
		_plant_food_tray.cancel_active_drag()
	if _shovel_active:
		_shovel_active = false
		_refresh_shovel_style()
		UiTheme.emit_bus1(self, &"shovel_toggled", false)
	if _plant_food_selected:
		_plant_food_selected = false
		if _plant_food_tray != null:
			_plant_food_tray.set_selected(false)
		UiTheme.emit_bus1(self, &"plant_food_selected", false)
	_show_drag_ghost(UiTheme.get_plant_icon(plant_id, 96), pointer_index, viewport_position, UiTheme.GOLD_BRIGHT)


func _on_seed_drag_moved(_plant_id: String, pointer_index: int, viewport_position: Vector2) -> void:
	_update_drag_ghost_position(pointer_index, viewport_position)


func _on_seed_drag_ended(_plant_id: String, pointer_index: int, _viewport_position: Vector2, _cancelled: bool) -> void:
	_hide_drag_ghost(pointer_index)


func _on_seed_cooldown_updated(plant_id: String, remaining_sec: float, total_sec: float) -> void:
	var pkt: SeedPacket = get_seed_packet(plant_id)
	if pkt != null:
		pkt.update_cooldown(remaining_sec, total_sec)


func _on_shovel_toggled(is_active: bool) -> void:
	if is_active and _intro_blocking:
		return
	_shovel_active = is_active
	_refresh_shovel_style()
	if is_active:
		_cancel_all_seed_packet_gestures()
		_clear_packet_selection_visuals()
		if _plant_food_selected:
			_plant_food_selected = false
			if _plant_food_tray != null:
				_plant_food_tray.set_selected(false)


func _on_level_loaded(level_number: int, _level_id: String) -> void:
	if _seed_packets.is_empty() or _current_level == null or _current_level.level_number != level_number:
		var lvl: LevelData = UiTheme.reg_get_level(self, level_number)
		if lvl != null:
			setup_for_level(lvl, lvl.starting_sun)


func _on_level_intro_stage_changed(stage: String) -> void:
	_intro_stage = stage
	match stage:
		"pan_zombies":
			_intro_blocking = true
			_clear_all_selections_silently()
			_sync_gesture_input_locks()
			if _active_banner_kind == "intro":
				_hide_center_banner()
			if _intro_hint_panel != null:
				_intro_hint_panel.visible = true
		"pan_back":
			_intro_blocking = true
			_sync_gesture_input_locks()
			if _intro_hint_panel != null:
				_intro_hint_panel.visible = false
		"ready":
			_intro_blocking = true
			_clear_all_selections_silently()
			_sync_gesture_input_locks()
			if _intro_hint_panel != null:
				_intro_hint_panel.visible = false
			_show_center_banner("READY...", Color(1.0, 0.30, 0.20, 1.0), Color(0.24, 0.05, 0.04, 0.88), 0.65, 86, 1.55, false, "intro")
		"set":
			_intro_blocking = true
			_sync_gesture_input_locks()
			if _intro_hint_panel != null:
				_intro_hint_panel.visible = false
			_show_center_banner("SET...", Color(1.0, 0.72, 0.16, 1.0), Color(0.26, 0.12, 0.03, 0.88), 0.65, 92, 1.55, false, "intro")
		"plant":
			_intro_blocking = false
			_sync_gesture_input_locks()
			if _intro_hint_panel != null:
				_intro_hint_panel.visible = false
			_show_center_banner("PLANT!", Color(1.0, 0.94, 0.24, 1.0), Color(0.14, 0.44, 0.12, 0.94), 0.55, 108, 1.70, true, "intro")
		"complete":
			_intro_blocking = false
			_sync_gesture_input_locks()
			if _intro_hint_panel != null:
				_intro_hint_panel.visible = false
			if _active_banner_kind == "intro":
				_hide_center_banner()


func _on_wave_started(wave_index: int, total_waves: int, is_flag_wave: bool) -> void:
	var safe_total: int = maxi(1, total_waves)
	var ratio: float = clampf(float(wave_index) / float(safe_total), 0.0, 1.0)
	_apply_wave_progress(wave_index, safe_total, ratio)
	if _wave_status_label != null:
		if wave_index >= safe_total:
			_wave_status_label.text = "FINAL!"
			_wave_status_label.visible = true
		elif is_flag_wave:
			_wave_status_label.text = "HUGE WAVE!"
			_wave_status_label.visible = true
		else:
			_wave_status_label.text = ""
			_wave_status_label.visible = false


func _on_wave_progress_changed(current_wave: int, total_waves: int, progress_ratio: float) -> void:
	_apply_wave_progress(current_wave, total_waves, progress_ratio)


func _on_huge_wave_approaching(_wave_index: int) -> void:
	if _wave_status_label != null:
		_wave_status_label.text = "HUGE WAVE APPROACHING!"
	_show_center_banner(
		"A HUGE WAVE OF ZOMBIES IS APPROACHING!",
		Color(1.0, 0.24, 0.18, 1.0),
		Color(0.24, 0.05, 0.04, 0.92),
		2.8,
		46,
		0.76,
		true
	)


func _on_final_wave_approaching() -> void:
	if _wave_status_label != null:
		_wave_status_label.text = "FINAL WAVE!"
	_show_center_banner(
		"FINAL WAVE!",
		Color(1.0, 0.86, 0.22, 1.0),
		Color(0.32, 0.05, 0.04, 0.94),
		2.4,
		62,
		1.40,
		true
	)


func _on_level_completed(level_number: int, unlocked_plants: PackedStringArray) -> void:
	_clear_all_selections_silently()
	reset_speed_to_normal()
	_show_victory_modal(level_number, unlocked_plants)
	_sync_gesture_input_locks()


func _on_level_failed(level_number: int, breached_lane: int) -> void:
	_clear_all_selections_silently()
	reset_speed_to_normal()
	_show_defeat_modal(level_number, breached_lane)
	_sync_gesture_input_locks()


func _on_fusion_discovered(_recipe_id: String, result_plant_id: String) -> void:
	_refresh_almanac_badge()
	var result_plant: PlantData = UiTheme.reg_get_plant(self, result_plant_id)
	var result_name: String = result_plant.display_name if result_plant != null else UiTheme.format_identifier(result_plant_id)
	_show_toast("NEW FUSION DISCOVERED: %s!" % result_name, UiTheme.GOLD_BRIGHT, 3.0)


func _on_fusion_rejected(_lane: int, _col: int, _base_plant_id: String, _catalyst_plant_id: String, reason: String) -> void:
	var msg: String = "Cannot fuse those plants!"
	match reason:
		"insufficient_sun":
			msg = "Not enough Sun!"
		"on_cooldown":
			msg = "Seed packet is recharging!"
		"no_recipe":
			msg = "No fusion recipe for that pair."
		"locked_recipe", "recipe_locked":
			msg = "Fusion recipe unlocks in a later level."
		"plant_locked":
			msg = "Seed not unlocked in this level."
		_:
			if not reason.is_empty():
				msg = UiTheme.format_identifier(reason)
	_show_toast(msg, Color(1.0, 0.62, 0.56, 1.0), 1.6)


func _on_catalog_reloaded(_is_valid: bool, _error_count: int) -> void:
	_refresh_almanac_badge()


func _on_almanac_open_requested(_initial_tab: String, _focus_id: String) -> void:
	_cancel_all_seed_packet_gestures()
	reset_speed_to_normal()


func _on_level_select_requested() -> void:
	_cancel_all_seed_packet_gestures()
	reset_speed_to_normal()


func _on_pause_toggled(is_paused: bool) -> void:
	if is_paused:
		_cancel_all_seed_packet_gestures()
		_hide_drag_ghost()
		reset_speed_to_normal()
