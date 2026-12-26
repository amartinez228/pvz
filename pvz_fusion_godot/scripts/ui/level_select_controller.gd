class_name LevelSelectController
extends Control

## Adventure Level 1-5 Selector & Pause overlay (root of res://scenes/ui/level_select_overlay.tscn).
## Runs with PROCESS_MODE_ALWAYS so it remains interactive while the lawn simulation is paused.
## Reads levels exclusively from FusionRegistry and communicates solely via EventBus.

const PROGRESS_SAVE_PATH: String = "user://campaign_progress.json"

var _cleared_levels: Dictionary = {}
var _show_close_button: bool = true
var _ui_built: bool = false
var _signals_connected: bool = false
var _displayed_level_count: int = 0

var _safe_area_root: SafeAreaContainer = null
var _close_button: Button = null
var _almanac_button: Button = null
var _levels_list: VBoxContainer = null
var _progress_summary_label: Label = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_ensure_ui_built()
	_load_campaign_progress()
	_connect_event_bus()
	_rebuild_level_cards()


func _exit_tree() -> void:
	_disconnect_event_bus()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _is_higher_overlay_visible():
		return
	if event.is_action_pressed(&"ui_cancel") and _show_close_button:
		get_viewport().set_input_as_handled()
		close_menu()


func _is_higher_overlay_visible() -> bool:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return false
	for sibling: Node in parent_node.get_children():
		if sibling == self:
			continue
		if sibling is FusionAlmanacController and (sibling as Control).visible:
			return true
	return false


# ------------------------------------------------------------------------------
# Public Contract for main_controller.gd
# ------------------------------------------------------------------------------

func open_menu(show_close_button: bool = true) -> void:
	_ensure_ui_built()
	_show_close_button = show_close_button
	if _close_button != null:
		_close_button.visible = _show_close_button
	Engine.time_scale = 1.0
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			tree.paused = true
	_rebuild_level_cards()
	visible = true


func close_menu() -> void:
	if not visible:
		return
	visible = false
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			tree.paused = false
	UiTheme.emit_bus1(self, &"pause_toggled", false)
	UiTheme.emit_bus1(self, &"sfx_requested", "ui_cancel")


func mark_level_cleared(level_number: int) -> void:
	if level_number <= 0:
		return
	_cleared_levels[level_number] = true
	_save_campaign_progress()
	if _ui_built:
		_rebuild_level_cards()


func is_level_cleared(level_number: int) -> bool:
	return _cleared_levels.has(level_number)


func get_displayed_level_count() -> int:
	return _displayed_level_count


func is_close_button_visible() -> bool:
	return _close_button != null and _close_button.visible


func trigger_play_level(level_number: int) -> void:
	_on_play_level_pressed(level_number)


# ------------------------------------------------------------------------------
# UI Construction
# ------------------------------------------------------------------------------

func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true

	var backdrop: ColorRect = get_node_or_null("Backdrop") as ColorRect
	if backdrop == null:
		backdrop = ColorRect.new()
		backdrop.name = "Backdrop"
		backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
		backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
		backdrop.color = Color(0.04, 0.08, 0.05, 0.80)
		add_child(backdrop)

	_safe_area_root = get_node_or_null("SafeAreaRoot") as SafeAreaContainer
	if _safe_area_root == null:
		_safe_area_root = SafeAreaContainer.new()
		_safe_area_root.name = "SafeAreaRoot"
		_safe_area_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_safe_area_root.extra_padding = Vector4(28.0, 20.0, 28.0, 20.0)
		add_child(_safe_area_root)

	var main_panel: PanelContainer = PanelContainer.new()
	main_panel.name = "LevelSelectPanel"
	main_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_panel.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(UiTheme.WOOD_DARK, UiTheme.GOLD_BRIGHT, 4, 20, 12, 24, 18)
	)
	_safe_area_root.add_child(main_panel)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override(&"separation", 14)
	main_panel.add_child(root_vbox)

	# --- Header ---
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override(&"separation", 14)
	root_vbox.add_child(header)

	var title_vbox: VBoxContainer = VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.add_theme_constant_override(&"separation", 2)
	header.add_child(title_vbox)

	var title_lbl: Label = Label.new()
	title_lbl.text = "ADVENTURE LEVELS (DAY LAWN)"
	UiTheme.style_label(title_lbl, 34, UiTheme.GOLD_BRIGHT, 4)
	title_vbox.add_child(title_lbl)

	_progress_summary_label = Label.new()
	_progress_summary_label.text = "Select a stage to play • Plant seeds on top of each other to discover Fusions!"
	UiTheme.style_label(_progress_summary_label, 16, UiTheme.PARCHMENT_BG, 2)
	title_vbox.add_child(_progress_summary_label)

	_almanac_button = Button.new()
	_almanac_button.name = "OpenAlmanacButton"
	_almanac_button.text = "Fusion Almanac"
	_almanac_button.icon = UiTheme.get_book_icon(34)
	_almanac_button.custom_minimum_size = Vector2(236.0, 76.0)
	_almanac_button.focus_mode = Control.FOCUS_NONE
	UiTheme.style_button(_almanac_button, Color(0.50, 0.27, 0.13, 1.0), UiTheme.GOLD_BRIGHT, Color.WHITE, 14, 20)
	_almanac_button.pressed.connect(_on_open_almanac_pressed)
	header.add_child(_almanac_button)

	_close_button = Button.new()
	_close_button.name = "ResumeButton"
	_close_button.text = "Resume"
	_close_button.custom_minimum_size = Vector2(156.0, 76.0)
	_close_button.focus_mode = Control.FOCUS_NONE
	UiTheme.style_button(_close_button, UiTheme.EMERALD_MAIN, UiTheme.GOLD_TRIM, Color.WHITE, 14, 22)
	_close_button.pressed.connect(_on_close_pressed)
	header.add_child(_close_button)

	# --- Scrollable Level Cards ---
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "LevelsScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 16
	root_vbox.add_child(scroll)

	_levels_list = VBoxContainer.new()
	_levels_list.name = "LevelsList"
	_levels_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_levels_list.add_theme_constant_override(&"separation", 12)
	scroll.add_child(_levels_list)

	# --- Footer Quick Legend ---
	var footer_panel: PanelContainer = PanelContainer.new()
	footer_panel.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(Color(0.16, 0.09, 0.04, 0.90), UiTheme.GOLD_TRIM, 2, 12, 0, 16, 8)
	)
	root_vbox.add_child(footer_panel)

	var footer_lbl: Label = Label.new()
	footer_lbl.text = "Controls: Tap or Drag seed packets to plant/fuse • Swipe or Tap sun orbs to collect • Use 2x Speed for fast waves"
	footer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(footer_lbl, 15, UiTheme.PARCHMENT_CARD, 1)
	footer_panel.add_child(footer_lbl)


func _rebuild_level_cards() -> void:
	if _levels_list == null:
		return
	for child: Node in _levels_list.get_children():
		_levels_list.remove_child(child)
		child.queue_free()

	var levels: Array[LevelData] = UiTheme.reg_get_all_levels(self)
	_displayed_level_count = levels.size()

	var cleared_count: int = 0
	for lvl: LevelData in levels:
		if lvl != null and is_level_cleared(lvl.level_number):
			cleared_count += 1

	if _progress_summary_label != null:
		var disc_fusions: int = UiTheme.reg_get_discovered_fusion_ids(self).size()
		var total_fusions: int = UiTheme.reg_get_all_recipes(self).size()
		_progress_summary_label.text = "Cleared: %d / %d Stages  •  Fusions Discovered: %d / %d" % [
			cleared_count,
			levels.size(),
			disc_fusions,
			total_fusions,
		]

	for lvl: LevelData in levels:
		if lvl == null:
			continue
		_levels_list.add_child(_create_level_card(lvl))


func _create_level_card(lvl: LevelData) -> PanelContainer:
	var cleared: bool = is_level_cleared(lvl.level_number)
	var card: PanelContainer = PanelContainer.new()
	card.name = "LevelCard_%d" % lvl.level_number
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var border_col: Color = UiTheme.GOLD_BRIGHT if cleared else UiTheme.GOLD_TRIM
	var bg_col: Color = Color(0.97, 0.94, 0.84, 1.0) if cleared else UiTheme.PARCHMENT_BG
	card.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(bg_col, border_col, 3, 14, 4, 16, 12)
	)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override(&"separation", 16)
	card.add_child(hbox)

	# Left Stage Badge + Cleared Star
	var stage_badge: PanelContainer = PanelContainer.new()
	stage_badge.custom_minimum_size = Vector2(106.0, 100.0)
	var badge_bg: Color = UiTheme.EMERALD_DARK if cleared else UiTheme.WOOD_MID
	stage_badge.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(badge_bg, border_col, 3, 12, 2, 8, 6)
	)
	hbox.add_child(stage_badge)

	var badge_vbox: VBoxContainer = VBoxContainer.new()
	badge_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	badge_vbox.add_theme_constant_override(&"separation", 4)
	stage_badge.add_child(badge_vbox)

	var num_lbl: Label = Label.new()
	num_lbl.text = "1-%d" % lvl.level_number
	num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(num_lbl, 28, UiTheme.GOLD_BRIGHT, 3)
	badge_vbox.add_child(num_lbl)

	var star_icon: TextureRect = TextureRect.new()
	star_icon.texture = UiTheme.get_star_icon(30, cleared)
	star_icon.custom_minimum_size = Vector2(30.0, 30.0)
	star_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	star_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	star_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	badge_vbox.add_child(star_icon)

	# Middle Info + Zombie Preview Strip
	var info_vbox: VBoxContainer = VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.add_theme_constant_override(&"separation", 6)
	hbox.add_child(info_vbox)

	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override(&"separation", 10)
	info_vbox.add_child(title_row)

	var title_lbl: Label = Label.new()
	title_lbl.text = lvl.display_name if not lvl.display_name.is_empty() else ("Adventure 1-%d" % lvl.level_number)
	UiTheme.style_label(title_lbl, 23, UiTheme.INK_DARK, 0)
	title_row.add_child(title_lbl)

	if cleared:
		var cleared_pill: PanelContainer = PanelContainer.new()
		cleared_pill.add_theme_stylebox_override(
			&"panel",
			UiTheme.make_panel_style(UiTheme.EMERALD_MAIN, UiTheme.GOLD_BRIGHT, 2, 8, 0, 8, 2)
		)
		var cl_lbl: Label = Label.new()
		cl_lbl.text = "CLEARED"
		UiTheme.style_label(cl_lbl, 13, Color.WHITE, 2)
		cleared_pill.add_child(cl_lbl)
		title_row.add_child(cleared_pill)

	# Meta Stats Row
	var flag_count: int = 0
	for w: WaveData in lvl.spawn_timeline:
		if w != null and w.is_flag_wave:
			flag_count += 1
	var flag_word: String = "Flag" if flag_count == 1 else "Flags"
	var meta_lbl: Label = Label.new()
	meta_lbl.text = "%d Waves (%d %s)  •  Starting Sun: %d  •  Difficulty: %.1fx" % [
		lvl.wave_count,
		flag_count,
		flag_word,
		lvl.starting_sun,
		lvl.difficulty_multiplier,
	]
	UiTheme.style_label(meta_lbl, 15, UiTheme.INK_MUTED, 0)
	info_vbox.add_child(meta_lbl)

	# Zombie Preview Strip (wraps cleanly across 5-7 zombies on all aspect ratios)
	var zombies_row: HFlowContainer = HFlowContainer.new()
	zombies_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zombies_row.add_theme_constant_override(&"h_separation", 8)
	zombies_row.add_theme_constant_override(&"v_separation", 6)
	info_vbox.add_child(zombies_row)

	var z_prefix: Label = Label.new()
	z_prefix.text = "Zombies:"
	z_prefix.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiTheme.style_label(z_prefix, 14, UiTheme.INK_DARK, 0)
	zombies_row.add_child(z_prefix)

	for z_id: String in lvl.allowed_zombies:
		var zdata: ZombieData = UiTheme.reg_get_zombie(self, z_id)
		var is_hyb: bool = zdata != null and zdata.is_hybrid
		var z_chip: PanelContainer = PanelContainer.new()
		var chip_bg: Color = Color(0.95, 0.88, 0.99, 1.0) if is_hyb else UiTheme.PARCHMENT_CARD
		var chip_border: Color = UiTheme.HYBRID_PURPLE if is_hyb else Color(0.68, 0.58, 0.42, 1.0)
		z_chip.add_theme_stylebox_override(
			&"panel",
			UiTheme.make_panel_style(chip_bg, chip_border, 2, 8, 1, 6, 3)
		)
		var chip_h: HBoxContainer = HBoxContainer.new()
		chip_h.add_theme_constant_override(&"separation", 5)
		z_chip.add_child(chip_h)

		var z_icon: TextureRect = TextureRect.new()
		z_icon.texture = UiTheme.get_zombie_icon(z_id, 44)
		z_icon.custom_minimum_size = Vector2(36.0, 36.0)
		z_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		z_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		chip_h.add_child(z_icon)

		var z_name_lbl: Label = Label.new()
		var short_name: String = zdata.display_name if zdata != null else UiTheme.format_identifier(z_id)
		short_name = short_name.replace(" Zombie", "")
		z_name_lbl.text = ("%s (Hybrid)" % short_name) if is_hyb else short_name
		z_name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		UiTheme.style_label(z_name_lbl, 13, Color(0.42, 0.14, 0.58, 1.0) if is_hyb else UiTheme.INK_DARK, 0)
		chip_h.add_child(z_name_lbl)

		zombies_row.add_child(z_chip)

	# Right Play Level Button
	var play_btn: Button = Button.new()
	play_btn.name = "PlayLevel_%d" % lvl.level_number
	play_btn.text = "PLAY\nLEVEL %d" % lvl.level_number
	play_btn.custom_minimum_size = Vector2(180.0, 96.0)
	play_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	play_btn.focus_mode = Control.FOCUS_NONE
	play_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	UiTheme.style_button(play_btn, UiTheme.EMERALD_MAIN, UiTheme.GOLD_BRIGHT, Color.WHITE, 14, 22)
	var target_level: int = lvl.level_number
	play_btn.pressed.connect(func() -> void: _on_play_level_pressed(target_level))
	hbox.add_child(play_btn)

	return card


# ------------------------------------------------------------------------------
# Button & Signal Handlers
# ------------------------------------------------------------------------------

func _on_play_level_pressed(level_number: int) -> void:
	visible = false
	Engine.time_scale = 1.0
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			tree.paused = false
	UiTheme.emit_bus1(self, &"pause_toggled", false)
	UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
	UiTheme.emit_bus1(self, &"level_start_requested", level_number)


func _on_open_almanac_pressed() -> void:
	UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
	UiTheme.emit_bus2(self, &"almanac_open_requested", "fusions", "")


func _on_close_pressed() -> void:
	close_menu()


func _connect_event_bus() -> void:
	if _signals_connected:
		return
	var bus: Node = UiTheme.get_event_bus(self)
	if bus == null:
		return
	_signals_connected = true
	bus.connect(&"level_completed", _on_level_completed)
	bus.connect(&"catalog_reloaded", _on_catalog_reloaded)


func _disconnect_event_bus() -> void:
	if not _signals_connected:
		return
	_signals_connected = false
	var bus: Node = UiTheme.get_event_bus(self)
	if bus == null:
		return
	if bus.is_connected(&"level_completed", _on_level_completed):
		bus.disconnect(&"level_completed", _on_level_completed)
	if bus.is_connected(&"catalog_reloaded", _on_catalog_reloaded):
		bus.disconnect(&"catalog_reloaded", _on_catalog_reloaded)


func _on_level_completed(level_number: int, _unlocked_plants: PackedStringArray) -> void:
	mark_level_cleared(level_number)


func _on_catalog_reloaded(_is_valid: bool, _error_count: int) -> void:
	if _ui_built:
		_rebuild_level_cards()


# ------------------------------------------------------------------------------
# Lightweight Campaign Progress Persistence
# ------------------------------------------------------------------------------

func _save_campaign_progress() -> void:
	var cleared_arr: Array[int] = []
	var keys: Array = _cleared_levels.keys()
	for i: int in range(keys.size()):
		var k: Variant = keys[i]
		if k is int:
			cleared_arr.append(k as int)
	cleared_arr.sort()
	var payload: Dictionary = {
		"schema_version": 1,
		"cleared_levels": cleared_arr,
	}
	UiTheme.write_text_atomic(PROGRESS_SAVE_PATH, JSON.stringify(payload, "\t"))


func _load_campaign_progress() -> void:
	if not FileAccess.file_exists(PROGRESS_SAVE_PATH):
		return
	var file: FileAccess = FileAccess.open(PROGRESS_SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return
	var dict: Dictionary = parsed as Dictionary
	var raw_arr: Variant = dict.get("cleared_levels", null)
	if not (raw_arr is Array):
		return
	var arr: Array = raw_arr as Array
	for i: int in range(arr.size()):
		var item: Variant = arr[i]
		if item is int:
			_cleared_levels[item as int] = true
		elif item is float:
			var f: float = item as float
			if is_finite(f) and floorf(f) == f:
				_cleared_levels[int(f)] = true
