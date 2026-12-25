class_name HudController
extends Control

## PvZ2-styled decoupled gameplay HUD controller (root of res://scenes/ui/hud.tscn).
## Communicates exclusively through EventBus signals and read-only FusionRegistry lookups.
## Passive layout containers strictly use MOUSE_FILTER_IGNORE so lawn touches pass through.

const SEED_PACKET_SCENE: PackedScene = preload("res://scenes/ui/seed_packet.tscn")

var _current_level: LevelData = null
var _current_level_number: int = 1
var _current_sun: int = 500
var _speed_multiplier: float = 1.0
var _shovel_active: bool = false
var _selected_plant_id: String = ""
var _total_waves: int = 10
var _current_wave: int = 0
var _flag_wave_indices: Array[int] = []
var _flag_markers: Array[TextureRect] = []
var _seed_packets: Array[SeedPacket] = []
var _packets_by_id: Dictionary = {}
var _signals_connected: bool = false
var _ui_built: bool = false

# Top-left Seed Bank & Sun Counter
var _safe_area_root: SafeAreaContainer = null
var _sun_card: PanelContainer = null
var _sun_value_label: Label = null
var _sun_delta_label: Label = null
var _sun_pop_tween: Tween = null
var _sun_delta_tween: Tween = null
var _seed_row: HBoxContainer = null
var _level_title_pill: PanelContainer = null
var _level_title_label: Label = null
var _level_tip_label: Label = null

# Top-right Action Buttons
var _shovel_button: Button = null
var _shovel_status_label: Label = null
var _speed_button: Button = null
var _speed_value_label: Label = null
var _almanac_button: Button = null
var _almanac_badge_label: Label = null
var _levels_button: Button = null
var _levels_stage_label: Label = null

# Toast, Wave Progress Bar & Banners
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_tween: Tween = null
var _wave_label: Label = null
var _wave_status_label: Label = null
var _wave_fill: ColorRect = null
var _wave_marker: Panel = null
var _flag_markers_layer: Control = null
var _banner_overlay: Control = null
var _banner_panel: PanelContainer = null
var _banner_label: Label = null
var _banner_tween: Tween = null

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
	_refresh_almanac_badge()
	_refresh_shovel_style()
	_refresh_speed_style()


func _exit_tree() -> void:
	_disconnect_event_bus()
	if not is_equal_approx(Engine.time_scale, 1.0):
		Engine.time_scale = 1.0


func _unhandled_input(event: InputEvent) -> void:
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


func _is_paused_or_modal_open() -> bool:
	if _modal_overlay != null and _modal_overlay.visible:
		return true
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null and tree.paused:
			return true
	return false


func _cancel_all_seed_packet_gestures() -> void:
	for pkt: SeedPacket in _seed_packets:
		if is_instance_valid(pkt):
			pkt.cancel_active_drag()


# ------------------------------------------------------------------------------
# Public Contract for main_controller.gd
# ------------------------------------------------------------------------------

func setup_for_level(level_data: LevelData, initial_sun: int) -> void:
	_ensure_ui_built()
	_current_level = level_data
	_current_sun = maxi(0, initial_sun)
	_selected_plant_id = ""
	_shovel_active = false
	_current_wave = 0
	reset_speed_to_normal()
	_hide_modal()
	_refresh_shovel_style()
	_update_sun_display(_current_sun, 0, false)

	if level_data != null:
		_current_level_number = level_data.level_number
		_total_waves = maxi(1, level_data.wave_count)
		if _level_title_label != null:
			_level_title_label.text = level_data.display_name if not level_data.display_name.is_empty() else ("Level %d" % level_data.level_number)
		if _levels_stage_label != null:
			_levels_stage_label.text = "1-%d" % level_data.level_number
	else:
		_current_level_number = 1
		_total_waves = 10
		if _level_title_label != null:
			_level_title_label.text = "Day Lawn"
		if _levels_stage_label != null:
			_levels_stage_label.text = "1-1"

	_rebuild_seed_packets(level_data)
	_rebuild_wave_bar(level_data)
	_refresh_almanac_badge()

	if is_inside_tree():
		_show_center_banner("READY... SET... FUSE!", Color(0.98, 0.94, 0.35, 1.0), Color(0.14, 0.45, 0.16, 0.92), 1.45)


func reset_speed_to_normal() -> void:
	var changed: bool = not is_equal_approx(_speed_multiplier, 1.0) or not is_equal_approx(Engine.time_scale, 1.0)
	_speed_multiplier = 1.0
	Engine.time_scale = 1.0
	_refresh_speed_style()
	if changed:
		UiTheme.emit_bus1(self, &"game_speed_changed", 1.0)


# ------------------------------------------------------------------------------
# Read-only Inspection Helpers (useful for UI verification tests)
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


# ------------------------------------------------------------------------------
# UI Construction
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

	_build_top_bar()
	_build_toast_overlay()
	_build_wave_progress_bar()
	_build_banner_overlay()
	_build_modal_overlay()


func _build_top_bar() -> void:
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.anchor_left = 0.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_left = 14.0
	top_bar.offset_top = 8.0
	top_bar.offset_right = -14.0
	top_bar.offset_bottom = 162.0
	top_bar.add_theme_constant_override(&"separation", 12)
	_safe_area_root.add_child(top_bar)

	# --- Top-Left Wooden PvZ2 Seed Bank ---
	var seed_bank_panel: PanelContainer = PanelContainer.new()
	seed_bank_panel.name = "SeedBankPanel"
	seed_bank_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	seed_bank_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	seed_bank_panel.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(UiTheme.WOOD_MID, UiTheme.GOLD_TRIM, 4, 16, 6, 10, 8)
	)
	top_bar.add_child(seed_bank_panel)

	var bank_hbox: HBoxContainer = HBoxContainer.new()
	bank_hbox.name = "BankRow"
	bank_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bank_hbox.add_theme_constant_override(&"separation", 8)
	seed_bank_panel.add_child(bank_hbox)

	# Animated Sun Counter Card
	_sun_card = PanelContainer.new()
	_sun_card.name = "SunCounterCard"
	_sun_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sun_card.custom_minimum_size = Vector2(132.0, 136.0)
	_sun_card.pivot_offset = Vector2(66.0, 68.0)
	_sun_card.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(Color(0.32, 0.19, 0.08, 0.98), UiTheme.GOLD_BRIGHT, 3, 12, 3, 6, 6)
	)
	bank_hbox.add_child(_sun_card)

	var sun_vbox: VBoxContainer = VBoxContainer.new()
	sun_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sun_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	sun_vbox.add_theme_constant_override(&"separation", 2)
	_sun_card.add_child(sun_vbox)

	var sun_icon: TextureRect = TextureRect.new()
	sun_icon.name = "SunIcon"
	sun_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sun_icon.texture = UiTheme.get_sun_icon(54)
	sun_icon.custom_minimum_size = Vector2(54.0, 54.0)
	sun_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sun_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sun_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sun_vbox.add_child(sun_icon)

	var sun_value_pill: PanelContainer = PanelContainer.new()
	sun_value_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sun_value_pill.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(UiTheme.PARCHMENT_CARD, UiTheme.GOLD_TRIM, 2, 8, 0, 6, 2)
	)
	sun_vbox.add_child(sun_value_pill)

	_sun_value_label = Label.new()
	_sun_value_label.name = "SunValueLabel"
	_sun_value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sun_value_label.text = "500"
	_sun_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(_sun_value_label, 28, UiTheme.INK_DARK, 0)
	sun_value_pill.add_child(_sun_value_label)

	var sun_caption: Label = Label.new()
	sun_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sun_caption.text = "SUN"
	sun_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(sun_caption, 12, UiTheme.GOLD_BRIGHT, 2)
	sun_vbox.add_child(sun_caption)

	# Floating sun delta placed cleanly below the SeedBankPanel so it never overlaps the sun counter digits
	_sun_delta_label = Label.new()
	_sun_delta_label.name = "SunDeltaLabel"
	_sun_delta_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sun_delta_label.anchor_left = 0.0
	_sun_delta_label.anchor_top = 0.0
	_sun_delta_label.anchor_right = 0.0
	_sun_delta_label.anchor_bottom = 0.0
	_sun_delta_label.offset_left = 22.0
	_sun_delta_label.offset_top = 164.0
	_sun_delta_label.offset_right = 166.0
	_sun_delta_label.offset_bottom = 198.0
	_sun_delta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sun_delta_label.visible = false
	UiTheme.style_label(_sun_delta_label, 24, UiTheme.GOLD_BRIGHT, 4)
	_safe_area_root.add_child(_sun_delta_label)

	# Seed Packet Container
	_seed_row = HBoxContainer.new()
	_seed_row.name = "SeedRow"
	_seed_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seed_row.add_theme_constant_override(&"separation", 8)
	bank_hbox.add_child(_seed_row)

	# --- Center Flexible Spacer + Compact Stage Pill ---
	var center_spacer: CenterContainer = CenterContainer.new()
	center_spacer.name = "CenterSpacer"
	center_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_spacer.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top_bar.add_child(center_spacer)

	_level_title_pill = PanelContainer.new()
	_level_title_pill.name = "LevelTitlePill"
	_level_title_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_title_pill.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(Color(0.16, 0.10, 0.05, 0.84), UiTheme.GOLD_TRIM, 2, 12, 3, 14, 6)
	)
	center_spacer.add_child(_level_title_pill)

	var title_vbox: VBoxContainer = VBoxContainer.new()
	title_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_vbox.add_theme_constant_override(&"separation", 1)
	_level_title_pill.add_child(title_vbox)

	_level_title_label = Label.new()
	_level_title_label.name = "LevelTitleLabel"
	_level_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_title_label.text = "Adventure 1-1: Day Lawn"
	_level_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(_level_title_label, 18, UiTheme.GOLD_BRIGHT, 2)
	title_vbox.add_child(_level_title_label)

	_level_tip_label = Label.new()
	_level_tip_label.name = "LevelTipLabel"
	_level_tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_tip_label.text = "Plant onto another plant to FUSE!"
	_level_tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(_level_tip_label, 13, Color(0.95, 0.96, 0.86, 0.92), 2)
	title_vbox.add_child(_level_tip_label)

	# --- Top-Right Action Controls ---
	var actions_row: HBoxContainer = HBoxContainer.new()
	actions_row.name = "ActionButtonsRow"
	actions_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	actions_row.add_theme_constant_override(&"separation", 10)
	top_bar.add_child(actions_row)

	# 1. Shovel Button (>= 122x100 px)
	_shovel_button = _make_action_button("ShovelButton", Vector2(126.0, 122.0))
	_shovel_button.pressed.connect(_on_shovel_button_pressed)
	actions_row.add_child(_shovel_button)

	var shovel_box: VBoxContainer = _make_button_vbox(_shovel_button)
	var shovel_icon: TextureRect = TextureRect.new()
	shovel_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shovel_icon.texture = UiTheme.get_shovel_icon(50)
	shovel_icon.custom_minimum_size = Vector2(50.0, 50.0)
	shovel_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shovel_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shovel_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	shovel_box.add_child(shovel_icon)

	var shovel_lbl: Label = Label.new()
	shovel_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shovel_lbl.text = "SHOVEL"
	shovel_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(shovel_lbl, 16, Color.WHITE, 2)
	shovel_box.add_child(shovel_lbl)

	_shovel_status_label = Label.new()
	_shovel_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shovel_status_label.text = "DIG"
	_shovel_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(_shovel_status_label, 12, Color(0.92, 0.88, 0.78, 0.9), 2)
	shovel_box.add_child(_shovel_status_label)

	# 2. 2x Speed Toggle Button (>= 122x122 px)
	_speed_button = _make_action_button("SpeedButton", Vector2(122.0, 122.0))
	_speed_button.pressed.connect(_on_speed_button_pressed)
	actions_row.add_child(_speed_button)

	var speed_box: VBoxContainer = _make_button_vbox(_speed_button)
	_speed_value_label = Label.new()
	_speed_value_label.name = "SpeedValueLabel"
	_speed_value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speed_value_label.text = "1x"
	_speed_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(_speed_value_label, 34, Color.WHITE, 3)
	speed_box.add_child(_speed_value_label)

	var speed_sub: Label = Label.new()
	speed_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_sub.text = "SPEED"
	speed_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(speed_sub, 14, Color(0.94, 0.96, 0.88, 0.95), 2)
	speed_box.add_child(speed_sub)

	# 3. Almanac Button (>= 136x122 px)
	_almanac_button = _make_action_button("AlmanacButton", Vector2(138.0, 122.0))
	_almanac_button.pressed.connect(_on_almanac_button_pressed)
	UiTheme.style_button(_almanac_button, Color(0.46, 0.25, 0.14, 0.98), UiTheme.GOLD_TRIM, Color.WHITE, 14, 16)
	actions_row.add_child(_almanac_button)

	var almanac_box: VBoxContainer = _make_button_vbox(_almanac_button)
	var book_icon: TextureRect = TextureRect.new()
	book_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	book_icon.texture = UiTheme.get_book_icon(40)
	book_icon.custom_minimum_size = Vector2(40.0, 40.0)
	book_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	book_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	book_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	almanac_box.add_child(book_icon)

	var almanac_lbl: Label = Label.new()
	almanac_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	almanac_lbl.text = "ALMANAC"
	almanac_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(almanac_lbl, 15, Color.WHITE, 2)
	almanac_box.add_child(almanac_lbl)

	var badge_pill: PanelContainer = PanelContainer.new()
	badge_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	badge_pill.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(Color(0.20, 0.11, 0.05, 0.95), UiTheme.GOLD_BRIGHT, 2, 8, 0, 8, 1)
	)
	almanac_box.add_child(badge_pill)

	_almanac_badge_label = Label.new()
	_almanac_badge_label.name = "AlmanacBadgeLabel"
	_almanac_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_almanac_badge_label.text = "0/11"
	_almanac_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(_almanac_badge_label, 14, UiTheme.GOLD_BRIGHT, 2)
	badge_pill.add_child(_almanac_badge_label)

	# 4. Levels / Pause Button (>= 132x122 px)
	_levels_button = _make_action_button("LevelsButton", Vector2(132.0, 122.0))
	_levels_button.pressed.connect(_on_levels_button_pressed)
	UiTheme.style_button(_levels_button, Color(0.22, 0.34, 0.44, 0.98), UiTheme.GOLD_TRIM, Color.WHITE, 14, 16)
	actions_row.add_child(_levels_button)

	var levels_box: VBoxContainer = _make_button_vbox(_levels_button)
	var pause_glyph: Label = Label.new()
	pause_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_glyph.text = "II"
	pause_glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(pause_glyph, 28, UiTheme.GOLD_BRIGHT, 3)
	levels_box.add_child(pause_glyph)

	var levels_lbl: Label = Label.new()
	levels_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	levels_lbl.text = "LEVELS"
	levels_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(levels_lbl, 15, Color.WHITE, 2)
	levels_box.add_child(levels_lbl)

	_levels_stage_label = Label.new()
	_levels_stage_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_levels_stage_label.text = "1-1"
	_levels_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(_levels_stage_label, 13, Color(0.86, 0.94, 1.0, 0.95), 2)
	levels_box.add_child(_levels_stage_label)


func _build_toast_overlay() -> void:
	var toast_holder: CenterContainer = CenterContainer.new()
	toast_holder.name = "ToastHolder"
	toast_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_holder.anchor_left = 0.0
	toast_holder.anchor_top = 0.0
	toast_holder.anchor_right = 1.0
	toast_holder.anchor_bottom = 0.0
	toast_holder.offset_top = 166.0
	toast_holder.offset_bottom = 224.0
	_safe_area_root.add_child(toast_holder)

	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastPanel"
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.visible = false
	_toast_panel.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(Color(0.22, 0.14, 0.04, 0.94), UiTheme.GOLD_BRIGHT, 3, 14, 6, 20, 8)
	)
	toast_holder.add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.name = "ToastLabel"
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(_toast_label, 22, UiTheme.GOLD_BRIGHT, 3)
	_toast_panel.add_child(_toast_label)


func _build_wave_progress_bar() -> void:
	var wave_panel: PanelContainer = PanelContainer.new()
	wave_panel.name = "WaveProgressPanel"
	wave_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wave_panel.anchor_left = 1.0
	wave_panel.anchor_top = 1.0
	wave_panel.anchor_right = 1.0
	wave_panel.anchor_bottom = 1.0
	wave_panel.offset_left = -454.0
	wave_panel.offset_top = -84.0
	wave_panel.offset_right = -16.0
	wave_panel.offset_bottom = -12.0
	wave_panel.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(Color(0.20, 0.12, 0.06, 0.94), UiTheme.GOLD_TRIM, 3, 14, 5, 14, 8)
	)
	_safe_area_root.add_child(wave_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override(&"separation", 6)
	wave_panel.add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(header)

	_wave_label = Label.new()
	_wave_label.name = "WaveLabel"
	_wave_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_label.text = "Wave 0 / 10"
	_wave_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_label(_wave_label, 18, Color.WHITE, 2)
	header.add_child(_wave_label)

	_wave_status_label = Label.new()
	_wave_status_label.name = "WaveStatusLabel"
	_wave_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_status_label.text = "Preparing Lawn..."
	_wave_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiTheme.style_label(_wave_status_label, 15, UiTheme.GOLD_BRIGHT, 2)
	header.add_child(_wave_status_label)

	var track_holder: Control = Control.new()
	track_holder.name = "TrackHolder"
	track_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_holder.custom_minimum_size = Vector2(404.0, 26.0)
	vbox.add_child(track_holder)

	var track_bg: Panel = Panel.new()
	track_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_bg.anchor_left = 0.0
	track_bg.anchor_top = 0.25
	track_bg.anchor_right = 1.0
	track_bg.anchor_bottom = 0.85
	track_bg.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(Color(0.09, 0.07, 0.05, 1.0), Color(0.55, 0.40, 0.20, 1.0), 2, 8, 0, 0, 0)
	)
	track_holder.add_child(track_bg)

	_wave_fill = ColorRect.new()
	_wave_fill.name = "WaveFill"
	_wave_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_fill.anchor_left = 0.0
	_wave_fill.anchor_top = 0.30
	_wave_fill.anchor_right = 0.0
	_wave_fill.anchor_bottom = 0.80
	_wave_fill.offset_left = 2.0
	_wave_fill.offset_right = -2.0
	_wave_fill.color = Color(0.32, 0.84, 0.28, 1.0)
	track_holder.add_child(_wave_fill)

	_flag_markers_layer = Control.new()
	_flag_markers_layer.name = "FlagMarkersLayer"
	_flag_markers_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flag_markers_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	track_holder.add_child(_flag_markers_layer)

	_wave_marker = Panel.new()
	_wave_marker.name = "WaveProgressPip"
	_wave_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_marker.anchor_left = 0.0
	_wave_marker.anchor_top = 0.55
	_wave_marker.anchor_right = 0.0
	_wave_marker.anchor_bottom = 0.55
	_wave_marker.offset_left = -8.0
	_wave_marker.offset_top = -8.0
	_wave_marker.offset_right = 8.0
	_wave_marker.offset_bottom = 8.0
	_wave_marker.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(Color(0.54, 0.96, 0.42, 1.0), Color(0.08, 0.24, 0.06, 1.0), 2, 8, 2, 0, 0)
	)
	track_holder.add_child(_wave_marker)


func _build_banner_overlay() -> void:
	_banner_overlay = get_node_or_null("BannerOverlay") as Control
	if _banner_overlay == null:
		_banner_overlay = Control.new()
		_banner_overlay.name = "BannerOverlay"
		_banner_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(_banner_overlay)
	_banner_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_banner_overlay.add_child(center)

	_banner_panel = PanelContainer.new()
	_banner_panel.name = "CenterBannerPanel"
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_panel.visible = false
	center.add_child(_banner_panel)

	_banner_label = Label.new()
	_banner_label.name = "CenterBannerLabel"
	_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(_banner_label, 48, Color(1.0, 0.22, 0.18, 1.0), 8, Color(0.08, 0.02, 0.02, 0.96))
	_banner_panel.add_child(_banner_label)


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
	if _seed_row == null:
		return
	for existing: SeedPacket in _seed_packets:
		if is_instance_valid(existing):
			existing.cancel_active_drag()
			_seed_row.remove_child(existing)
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
		_seed_row.add_child(packet)
		packet.setup(pdata, _current_sun)
		_seed_packets.append(packet)
		_packets_by_id[pid] = packet

	if _level_title_pill != null:
		_level_title_pill.visible = _seed_packets.size() <= 5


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
			var ratio: float = clampf(float(flag_wave) / float(_total_waves), 0.04, 1.0)
			var flag_icon: TextureRect = TextureRect.new()
			flag_icon.name = "FlagMarkerW%d" % flag_wave
			flag_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			flag_icon.texture = UiTheme.get_flag_icon(30, false)
			flag_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			flag_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			flag_icon.anchor_left = ratio
			flag_icon.anchor_right = ratio
			flag_icon.anchor_top = 0.0
			flag_icon.anchor_bottom = 0.0
			flag_icon.offset_left = -15.0
			flag_icon.offset_right = 15.0
			flag_icon.offset_top = -14.0
			flag_icon.offset_bottom = 16.0
			_flag_markers_layer.add_child(flag_icon)
			_flag_markers.append(flag_icon)

	_apply_wave_progress(0, _total_waves, 0.0)
	if _wave_status_label != null:
		_wave_status_label.text = "Prepare Defenses"


func _apply_wave_progress(current_wave: int, total_waves: int, ratio: float) -> void:
	_current_wave = maxi(0, current_wave)
	if total_waves > 0:
		_total_waves = total_waves
	var clamped: float = clampf(ratio, 0.0, 1.0)
	if _wave_label != null:
		_wave_label.text = "Wave %d / %d" % [_current_wave, _total_waves]
	if _wave_fill != null:
		_wave_fill.anchor_right = clamped
		_wave_fill.color = Color(0.32, 0.84, 0.28, 1.0).lerp(Color(0.96, 0.42, 0.16, 1.0), clamped)
	if _wave_marker != null:
		_wave_marker.anchor_left = clamped
		_wave_marker.anchor_right = clamped

	for i: int in range(mini(_flag_wave_indices.size(), _flag_markers.size())):
		var flag_wave: int = _flag_wave_indices[i]
		var marker: TextureRect = _flag_markers[i]
		if is_instance_valid(marker):
			var reached: bool = _current_wave >= flag_wave
			marker.texture = UiTheme.get_flag_icon(30, reached)
			marker.offset_top = -19.0 if reached else -14.0
			marker.offset_bottom = 11.0 if reached else 16.0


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
		_sun_pop_tween.tween_property(_sun_card, ^"scale", Vector2(1.14, 1.14), 0.10)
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
		UiTheme.style_button(_shovel_button, UiTheme.AMBER_MAIN, Color(1.0, 0.96, 0.45, 1.0), Color.WHITE, 14, 16)
		if _shovel_status_label != null:
			_shovel_status_label.text = "ACTIVE"
			_shovel_status_label.add_theme_color_override(&"font_color", Color(1.0, 0.98, 0.65, 1.0))
	else:
		UiTheme.style_button(_shovel_button, Color(0.34, 0.28, 0.24, 0.96), UiTheme.GOLD_TRIM, Color.WHITE, 14, 16)
		if _shovel_status_label != null:
			_shovel_status_label.text = "DIG"
			_shovel_status_label.add_theme_color_override(&"font_color", Color(0.90, 0.86, 0.78, 0.85))


func _refresh_speed_style() -> void:
	if _speed_button == null:
		return
	var is_fast: bool = _speed_multiplier > 1.5
	if is_fast:
		UiTheme.style_button(_speed_button, UiTheme.AMBER_MAIN, UiTheme.GOLD_BRIGHT, Color.WHITE, 14, 18)
		if _speed_value_label != null:
			_speed_value_label.text = ">> 2x"
	else:
		UiTheme.style_button(_speed_button, UiTheme.EMERALD_MAIN, UiTheme.GOLD_TRIM, Color.WHITE, 14, 18)
		if _speed_value_label != null:
			_speed_value_label.text = "1x"


func _refresh_almanac_badge() -> void:
	if _almanac_badge_label == null:
		return
	var total_recipes: int = UiTheme.reg_get_all_recipes(self).size()
	var discovered_count: int = UiTheme.reg_get_discovered_fusion_ids(self).size()
	_almanac_badge_label.text = "%d/%d" % [discovered_count, total_recipes]


func _show_center_banner(text: String, text_color: Color, bg_color: Color, hold_seconds: float = 2.1) -> void:
	if _banner_panel == null or _banner_label == null:
		return
	_banner_label.text = text
	UiTheme.style_label(_banner_label, 46, text_color, 8, Color(0.07, 0.02, 0.02, 0.96))
	_banner_panel.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(bg_color, UiTheme.GOLD_BRIGHT, 4, 18, 10, 34, 16)
	)
	_banner_panel.visible = true
	_banner_panel.modulate = Color(1.0, 1.0, 1.0, 1.0)

	if not is_inside_tree():
		return
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_panel.scale = Vector2(0.76, 0.76)
	_banner_tween = create_tween()
	_banner_tween.set_trans(Tween.TRANS_BACK)
	_banner_tween.set_ease(Tween.EASE_OUT)
	_banner_tween.tween_property(_banner_panel, ^"scale", Vector2.ONE, 0.24)
	_banner_tween.tween_interval(hold_seconds)
	_banner_tween.set_trans(Tween.TRANS_QUAD)
	_banner_tween.tween_property(_banner_panel, ^"modulate:a", 0.0, 0.45)
	_banner_tween.tween_callback(func() -> void:
		if is_instance_valid(_banner_panel):
			_banner_panel.visible = false
	)


func _show_toast(message: String, accent_color: Color, hold_seconds: float = 2.4) -> void:
	if _toast_panel == null or _toast_label == null:
		return
	_toast_label.text = message
	_toast_label.add_theme_color_override(&"font_color", accent_color)
	_toast_panel.visible = true
	_toast_panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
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
# Top-Right Button Handlers
# ------------------------------------------------------------------------------

func _on_shovel_button_pressed() -> void:
	if _is_paused_or_modal_open():
		return
	var next_active: bool = not _shovel_active
	if next_active and not _selected_plant_id.is_empty():
		_clear_packet_selection_visuals()
		UiTheme.emit_bus0(self, &"seed_selection_cleared")
	UiTheme.emit_bus1(self, &"shovel_toggled", next_active)
	UiTheme.emit_bus1(self, &"sfx_requested", "shovel" if next_active else "ui_cancel")


func _on_speed_button_pressed() -> void:
	if _is_paused_or_modal_open():
		return
	var next_speed: float = 1.0 if _speed_multiplier > 1.5 else 2.0
	_speed_multiplier = next_speed
	Engine.time_scale = next_speed
	_refresh_speed_style()
	UiTheme.emit_bus1(self, &"game_speed_changed", next_speed)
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
	bus.connect(&"seed_selected", _on_seed_selected)
	bus.connect(&"seed_selection_cleared", _on_seed_selection_cleared)
	bus.connect(&"seed_drag_started", _on_seed_drag_started)
	bus.connect(&"seed_cooldown_updated", _on_seed_cooldown_updated)
	bus.connect(&"shovel_toggled", _on_shovel_toggled)
	bus.connect(&"level_loaded", _on_level_loaded)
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
	_safe_disconnect(bus, &"seed_selected", _on_seed_selected)
	_safe_disconnect(bus, &"seed_selection_cleared", _on_seed_selection_cleared)
	_safe_disconnect(bus, &"seed_drag_started", _on_seed_drag_started)
	_safe_disconnect(bus, &"seed_cooldown_updated", _on_seed_cooldown_updated)
	_safe_disconnect(bus, &"shovel_toggled", _on_shovel_toggled)
	_safe_disconnect(bus, &"level_loaded", _on_level_loaded)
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


func _on_seed_selected(plant_id: String) -> void:
	_selected_plant_id = plant_id
	for pkt: SeedPacket in _seed_packets:
		if is_instance_valid(pkt):
			pkt.set_selected(pkt.get_plant_id() == plant_id)
	if _shovel_active:
		_shovel_active = false
		_refresh_shovel_style()
		UiTheme.emit_bus1(self, &"shovel_toggled", false)


func _on_seed_selection_cleared() -> void:
	_clear_packet_selection_visuals()


func _on_seed_drag_started(_plant_id: String, _pointer_index: int, _viewport_position: Vector2) -> void:
	if _shovel_active:
		_shovel_active = false
		_refresh_shovel_style()
		UiTheme.emit_bus1(self, &"shovel_toggled", false)


func _on_seed_cooldown_updated(plant_id: String, remaining_sec: float, total_sec: float) -> void:
	var pkt: SeedPacket = get_seed_packet(plant_id)
	if pkt != null:
		pkt.update_cooldown(remaining_sec, total_sec)


func _on_shovel_toggled(is_active: bool) -> void:
	_shovel_active = is_active
	_refresh_shovel_style()
	if is_active:
		_clear_packet_selection_visuals()


func _on_level_loaded(level_number: int, _level_id: String) -> void:
	if _seed_packets.is_empty() or _current_level == null or _current_level.level_number != level_number:
		var lvl: LevelData = UiTheme.reg_get_level(self, level_number)
		if lvl != null:
			setup_for_level(lvl, lvl.starting_sun)


func _on_wave_started(wave_index: int, total_waves: int, is_flag_wave: bool) -> void:
	var safe_total: int = maxi(1, total_waves)
	var ratio: float = clampf(float(wave_index) / float(safe_total), 0.0, 1.0)
	_apply_wave_progress(wave_index, safe_total, ratio)
	if _wave_status_label != null:
		if wave_index >= safe_total:
			_wave_status_label.text = "FINAL WAVE!"
		elif is_flag_wave:
			_wave_status_label.text = "HUGE WAVE!"
		else:
			_wave_status_label.text = "Wave Active"


func _on_wave_progress_changed(current_wave: int, total_waves: int, progress_ratio: float) -> void:
	_apply_wave_progress(current_wave, total_waves, progress_ratio)


func _on_huge_wave_approaching(_wave_index: int) -> void:
	if _wave_status_label != null:
		_wave_status_label.text = "HUGE WAVE APPROACHING!"
	_show_center_banner(
		"A HUGE WAVE OF ZOMBIES IS APPROACHING!",
		Color(1.0, 0.24, 0.18, 1.0),
		Color(0.24, 0.05, 0.04, 0.90),
		2.8
	)


func _on_final_wave_approaching() -> void:
	if _wave_status_label != null:
		_wave_status_label.text = "FINAL WAVE!"
	_show_center_banner(
		"FINAL WAVE!",
		Color(1.0, 0.86, 0.22, 1.0),
		Color(0.32, 0.05, 0.04, 0.92),
		2.4
	)


func _on_level_completed(level_number: int, unlocked_plants: PackedStringArray) -> void:
	_cancel_all_seed_packet_gestures()
	reset_speed_to_normal()
	_show_victory_modal(level_number, unlocked_plants)


func _on_level_failed(level_number: int, breached_lane: int) -> void:
	_cancel_all_seed_packet_gestures()
	reset_speed_to_normal()
	_show_defeat_modal(level_number, breached_lane)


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
		"locked_recipe":
			msg = "Fusion recipe unlocks in a later level."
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
		reset_speed_to_normal()
