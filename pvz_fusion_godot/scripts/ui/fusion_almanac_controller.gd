class_name FusionAlmanacController
extends Control

## Interactive PvZ2-styled Fusion Almanac (root of res://scenes/ui/fusion_almanac.tscn).
## Runs with PROCESS_MODE_ALWAYS inside SafeAreaContainer so opening it pauses
## the lawn cleanly while keeping all tabs, recipe links, and spoilers responsive.
## Reads exclusively from FusionRegistry and persists discovery to user://almanac_save.json.

const ALMANAC_SAVE_PATH: String = "user://almanac_save.json"

var _active_tab: String = "fusions"
var _zombie_filter: String = "all"
var _selected_id: String = ""
var _show_all_spoilers: bool = false
var _paused_by_self: bool = false
var _ui_built: bool = false
var _signals_connected: bool = false
var _listed_item_count: int = 0

var _safe_area_root: SafeAreaContainer = null
var _progress_label: Label = null
var _progress_fill: ColorRect = null
var _tab_fusions_btn: Button = null
var _tab_plants_btn: Button = null
var _tab_zombies_btn: Button = null
var _spoiler_toggle: CheckButton = null
var _close_button: Button = null
var _list_container: VBoxContainer = null
var _list_scroll: ScrollContainer = null
var _detail_container: VBoxContainer = null
var _detail_scroll: ScrollContainer = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_ensure_ui_built()
	load_almanac_state()
	_connect_event_bus()
	_refresh_progress_header()


func _exit_tree() -> void:
	_disconnect_event_bus()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close_almanac()


# ------------------------------------------------------------------------------
# Public Contract for main_controller.gd
# ------------------------------------------------------------------------------

func open_almanac(initial_tab: String = "fusions", focus_id: String = "") -> void:
	_ensure_ui_built()
	Engine.time_scale = 1.0
	var was_visible: bool = visible
	if not was_visible and is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			if not tree.paused:
				_paused_by_self = true
				tree.paused = true
			else:
				_paused_by_self = false
	visible = true
	set_active_tab(initial_tab, focus_id)


func close_almanac() -> void:
	if not visible:
		return
	save_almanac_state()
	visible = false
	if _paused_by_self and is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			tree.paused = false
	_paused_by_self = false
	UiTheme.emit_bus1(self, &"sfx_requested", "ui_cancel")
	UiTheme.emit_bus0(self, &"almanac_closed")


# ------------------------------------------------------------------------------
# Tab / Spoiler / Persistence API
# ------------------------------------------------------------------------------

func set_active_tab(tab_name: String, focus_id: String = "") -> void:
	_ensure_ui_built()
	var normalized: String = tab_name.to_lower().strip_edges()
	if normalized != "fusions" and normalized != "plants" and normalized != "zombies":
		normalized = "fusions"
	_active_tab = normalized
	_selected_id = focus_id
	if _active_tab == "zombies" and not focus_id.is_empty():
		var focused_z: ZombieData = UiTheme.reg_get_zombie(self, focus_id)
		if focused_z != null:
			if (_zombie_filter == "hybrid" and not focused_z.is_hybrid) or (_zombie_filter == "classic" and focused_z.is_hybrid):
				_zombie_filter = "all"
	_refresh_tab_styles()
	_refresh_progress_header()
	_rebuild_active_tab()


func get_active_tab() -> String:
	return _active_tab


func get_selected_id() -> String:
	return _selected_id


func get_listed_item_count() -> int:
	return _listed_item_count


func set_show_all_spoilers(enabled: bool) -> void:
	_show_all_spoilers = enabled
	if _spoiler_toggle != null and _spoiler_toggle.button_pressed != enabled:
		_spoiler_toggle.set_pressed_no_signal(enabled)
	if _ui_built:
		_rebuild_active_tab()


func is_showing_all_spoilers() -> bool:
	return _show_all_spoilers


func save_almanac_state(save_path: String = ALMANAC_SAVE_PATH) -> Error:
	var state: Dictionary = UiTheme.reg_serialize_almanac_state(self)
	var json_text: String = JSON.stringify(state, "\t")
	return UiTheme.write_text_atomic(save_path, json_text)


func load_almanac_state(save_path: String = ALMANAC_SAVE_PATH) -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var file: FileAccess = FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return false
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return false
	var issues: Array[String] = UiTheme.reg_deserialize_almanac_state(self, parsed as Dictionary)
	if _ui_built:
		_refresh_progress_header()
		if visible:
			_rebuild_active_tab()
	return issues.is_empty()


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
		backdrop.color = Color(0.05, 0.08, 0.06, 0.84)
		add_child(backdrop)

	_safe_area_root = get_node_or_null("SafeAreaRoot") as SafeAreaContainer
	if _safe_area_root == null:
		_safe_area_root = SafeAreaContainer.new()
		_safe_area_root.name = "SafeAreaRoot"
		_safe_area_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_safe_area_root.extra_padding = Vector4(20.0, 14.0, 20.0, 14.0)
		add_child(_safe_area_root)

	var book_panel: PanelContainer = PanelContainer.new()
	book_panel.name = "AlmanacBookPanel"
	book_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	book_panel.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(UiTheme.WOOD_DARK, UiTheme.GOLD_BRIGHT, 4, 20, 12, 20, 16)
	)
	_safe_area_root.add_child(book_panel)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override(&"separation", 14)
	book_panel.add_child(root_vbox)

	# --- Combined Header & >= 122px HIG-Compliant Tab Bar ---
	var header_hbox: HBoxContainer = HBoxContainer.new()
	header_hbox.name = "HeaderBar"
	header_hbox.add_theme_constant_override(&"separation", 12)
	root_vbox.add_child(header_hbox)

	# Left Title + Discovery Bar
	var brand_box: HBoxContainer = HBoxContainer.new()
	brand_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brand_box.add_theme_constant_override(&"separation", 12)
	header_hbox.add_child(brand_box)

	var book_icon: TextureRect = TextureRect.new()
	var painted_book: Texture2D = UiTheme.load_ui_texture("hud_icon_almanac")
	book_icon.texture = painted_book if painted_book != null else UiTheme.get_book_icon(64)
	book_icon.custom_minimum_size = Vector2(64.0, 64.0)
	book_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	book_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	book_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	brand_box.add_child(book_icon)

	var title_stack: VBoxContainer = VBoxContainer.new()
	title_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_stack.alignment = BoxContainer.ALIGNMENT_CENTER
	title_stack.add_theme_constant_override(&"separation", 6)
	brand_box.add_child(title_stack)

	var title_lbl: Label = Label.new()
	title_lbl.text = "FUSION ALMANAC"
	UiTheme.style_label(title_lbl, 30, UiTheme.GOLD_BRIGHT, 4)
	title_stack.add_child(title_lbl)

	_progress_label = Label.new()
	_progress_label.text = "Fusions Discovered: 0 / 11 (0%)"
	UiTheme.style_label(_progress_label, 16, UiTheme.PARCHMENT_CARD, 2)
	title_stack.add_child(_progress_label)

	var prog_track: Panel = Panel.new()
	prog_track.custom_minimum_size = Vector2(260.0, 14.0)
	prog_track.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(Color(0.11, 0.07, 0.03, 1.0), UiTheme.GOLD_TRIM, 2, 6, 0, 0, 0)
	)
	title_stack.add_child(prog_track)

	_progress_fill = ColorRect.new()
	_progress_fill.anchor_left = 0.0
	_progress_fill.anchor_top = 0.15
	_progress_fill.anchor_right = 0.0
	_progress_fill.anchor_bottom = 0.85
	_progress_fill.offset_left = 2.0
	_progress_fill.offset_right = -2.0
	_progress_fill.color = UiTheme.GOLD_BRIGHT
	prog_track.add_child(_progress_fill)

	# Center 3 Big Tabs (>= 122x122 touch target height!)
	var tabs_hbox: HBoxContainer = HBoxContainer.new()
	tabs_hbox.name = "TabsRow"
	tabs_hbox.add_theme_constant_override(&"separation", 8)
	header_hbox.add_child(tabs_hbox)

	_tab_fusions_btn = _make_tab_button("TabFusions", "FUSIONS")
	_tab_fusions_btn.pressed.connect(func() -> void:
		UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
		set_active_tab("fusions")
	)
	tabs_hbox.add_child(_tab_fusions_btn)

	_tab_plants_btn = _make_tab_button("TabPlants", "PLANTS")
	_tab_plants_btn.pressed.connect(func() -> void:
		UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
		set_active_tab("plants")
	)
	tabs_hbox.add_child(_tab_plants_btn)

	_tab_zombies_btn = _make_tab_button("TabZombies", "ZOMBIES")
	_tab_zombies_btn.pressed.connect(func() -> void:
		UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
		set_active_tab("zombies")
	)
	tabs_hbox.add_child(_tab_zombies_btn)

	# Right Spoiler Toggle + Close Button
	var right_controls: HBoxContainer = HBoxContainer.new()
	right_controls.add_theme_constant_override(&"separation", 10)
	header_hbox.add_child(right_controls)

	var spoiler_card: PanelContainer = PanelContainer.new()
	spoiler_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	spoiler_card.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(Color(0.30, 0.18, 0.09, 0.96), UiTheme.GOLD_TRIM, 2, 12, 2, 10, 8)
	)
	right_controls.add_child(spoiler_card)

	_spoiler_toggle = CheckButton.new()
	_spoiler_toggle.name = "ShowAllRecipesToggle"
	_spoiler_toggle.text = "Show All\nRecipes"
	_spoiler_toggle.focus_mode = Control.FOCUS_NONE
	_spoiler_toggle.add_theme_font_size_override(&"font_size", 15)
	_spoiler_toggle.add_theme_color_override(&"font_color", UiTheme.PARCHMENT_CARD)
	_spoiler_toggle.toggled.connect(func(pressed: bool) -> void:
		UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
		set_show_all_spoilers(pressed)
	)
	spoiler_card.add_child(_spoiler_toggle)

	_close_button = Button.new()
	_close_button.name = "CloseAlmanacButton"
	_close_button.text = "CLOSE"
	_close_button.custom_minimum_size = Vector2(132.0, 122.0)
	_close_button.focus_mode = Control.FOCUS_NONE
	UiTheme.style_button(_close_button, UiTheme.CRIMSON_MAIN, UiTheme.GOLD_BRIGHT, Color.WHITE, 14, 22)
	_close_button.pressed.connect(close_almanac)
	right_controls.add_child(_close_button)

	# --- Split-Pane Parchment Book Body ---
	var body_split: HBoxContainer = HBoxContainer.new()
	body_split.name = "BookBodySplit"
	body_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_split.add_theme_constant_override(&"separation", 16)
	root_vbox.add_child(body_split)

	# Left Page: Scrollable Index List
	var left_page: PanelContainer = PanelContainer.new()
	left_page.name = "LeftIndexPage"
	left_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_page.size_flags_stretch_ratio = 1.15
	left_page.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(UiTheme.PARCHMENT_BG, UiTheme.GOLD_TRIM, 3, 14, 4, 12, 12)
	)
	body_split.add_child(left_page)

	_list_scroll = ScrollContainer.new()
	_list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_scroll.scroll_deadzone = 16
	left_page.add_child(_list_scroll)

	_list_container = VBoxContainer.new()
	_list_container.name = "EntryList"
	_list_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_container.add_theme_constant_override(&"separation", 10)
	_list_scroll.add_child(_list_container)

	# Right Page: Detailed Inspector Panel
	var right_page: PanelContainer = PanelContainer.new()
	right_page.name = "RightDetailPage"
	right_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_page.size_flags_stretch_ratio = 0.95
	right_page.add_theme_stylebox_override(
		&"panel",
		UiTheme.make_panel_style(UiTheme.PARCHMENT_CARD, UiTheme.GOLD_BRIGHT, 3, 14, 4, 20, 18)
	)
	body_split.add_child(right_page)

	_detail_scroll = ScrollContainer.new()
	_detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail_scroll.scroll_deadzone = 16
	right_page.add_child(_detail_scroll)

	_detail_container = VBoxContainer.new()
	_detail_container.name = "DetailContainer"
	_detail_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_container.add_theme_constant_override(&"separation", 12)
	_detail_scroll.add_child(_detail_container)


func _make_tab_button(node_name: String, label_text: String) -> Button:
	var btn: Button = Button.new()
	btn.name = node_name
	btn.text = label_text
	btn.custom_minimum_size = Vector2(162.0, 122.0)
	btn.focus_mode = Control.FOCUS_NONE
	return btn


func _refresh_tab_styles() -> void:
	_apply_tab_state(_tab_fusions_btn, _active_tab == "fusions")
	_apply_tab_state(_tab_plants_btn, _active_tab == "plants")
	_apply_tab_state(_tab_zombies_btn, _active_tab == "zombies")


func _apply_tab_state(btn: Button, active: bool) -> void:
	if btn == null:
		return
	if active:
		UiTheme.style_button(btn, UiTheme.EMERALD_MAIN, UiTheme.GOLD_BRIGHT, Color.WHITE, 14, 21)
	else:
		UiTheme.style_button(btn, UiTheme.WOOD_MID, UiTheme.GOLD_TRIM, UiTheme.PARCHMENT_BG, 14, 20)


func _refresh_progress_header() -> void:
	var total: int = UiTheme.reg_get_all_recipes(self).size()
	var discovered: int = UiTheme.reg_get_discovered_fusion_ids(self).size()
	var ratio: float = UiTheme.reg_get_almanac_completion_ratio(self)
	var pct: int = int(roundf(ratio * 100.0))
	if _progress_label != null:
		_progress_label.text = "Fusions Discovered: %d / %d (%d%%)" % [discovered, total, pct]
	if _progress_fill != null:
		_progress_fill.anchor_right = clampf(ratio, 0.0, 1.0)


# ------------------------------------------------------------------------------
# Tab Rebuilders
# ------------------------------------------------------------------------------

func _clear_container(container: Container) -> void:
	if container == null:
		return
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _rebuild_active_tab() -> void:
	_clear_container(_list_container)
	_clear_container(_detail_container)
	_listed_item_count = 0

	match _active_tab:
		"fusions":
			_build_fusions_tab()
		"plants":
			_build_plants_tab()
		"zombies":
			_build_zombies_tab()


# ------------------------------------------------------------------------------
# TAB 1: FUSIONS
# ------------------------------------------------------------------------------

func _build_fusions_tab() -> void:
	var recipes: Array[FusionRecipe] = UiTheme.reg_get_all_recipes(self)
	_listed_item_count = recipes.size()
	if recipes.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "No fusion recipes loaded."
		UiTheme.style_label(empty_lbl, 20, UiTheme.INK_MUTED, 0)
		_list_container.add_child(empty_lbl)
		return

	var selected_recipe: FusionRecipe = null
	if not _selected_id.is_empty():
		selected_recipe = UiTheme.reg_get_recipe_by_id(self, _selected_id)
		if selected_recipe == null:
			# Also support focusing by result_plant_id
			var producing: Array[FusionRecipe] = UiTheme.reg_get_recipes_producing(self, _selected_id)
			if not producing.is_empty():
				selected_recipe = producing[0]
	if selected_recipe == null:
		selected_recipe = recipes[0]
	_selected_id = selected_recipe.id

	for recipe: FusionRecipe in recipes:
		var is_sel: bool = recipe.id == selected_recipe.id
		_list_container.add_child(_create_fusion_row_card(recipe, is_sel))

	_render_fusion_detail(selected_recipe)


func _create_fusion_row_card(recipe: FusionRecipe, is_selected: bool) -> PanelContainer:
	var discovered: bool = UiTheme.reg_is_fusion_discovered(self, recipe.id)
	var revealed: bool = discovered or _show_all_spoilers
	var base_plant: PlantData = UiTheme.reg_get_plant(self, recipe.base_plant_id)
	var cat_plant: PlantData = UiTheme.reg_get_plant(self, recipe.catalyst_plant_id)
	var res_plant: PlantData = UiTheme.reg_get_plant(self, recipe.result_plant_id)

	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg: Color = Color(1.0, 0.98, 0.86, 1.0) if is_selected else UiTheme.PARCHMENT_CARD
	var border: Color = UiTheme.EMERALD_MAIN if is_selected else (UiTheme.GOLD_BRIGHT if discovered else UiTheme.PARCHMENT_DARK)
	card.add_theme_stylebox_override(&"panel", UiTheme.make_panel_style(bg, border, 3 if is_selected else 2, 12, 2, 10, 8))

	var btn_overlay: Button = Button.new()
	btn_overlay.flat = true
	btn_overlay.focus_mode = Control.FOCUS_NONE
	btn_overlay.mouse_filter = Control.MOUSE_FILTER_PASS
	btn_overlay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_overlay.custom_minimum_size = Vector2(0.0, 86.0)
	var rec_id: String = recipe.id
	btn_overlay.pressed.connect(func() -> void:
		UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
		_selected_id = rec_id
		_rebuild_active_tab()
	)
	card.add_child(btn_overlay)

	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	row.add_theme_constant_override(&"separation", 10)
	btn_overlay.add_child(row)

	row.add_child(_make_mini_plant_badge(recipe.base_plant_id, base_plant.display_name if base_plant != null else recipe.base_plant_id, false))
	row.add_child(_make_operator_label("+"))
	row.add_child(_make_mini_plant_badge(recipe.catalyst_plant_id, cat_plant.display_name if cat_plant != null else recipe.catalyst_plant_id, false))
	row.add_child(_make_operator_label("="))
	var res_label: String = (res_plant.display_name if res_plant != null else recipe.result_plant_id) if revealed else "???"
	row.add_child(_make_mini_plant_badge(recipe.result_plant_id, res_label, not revealed))

	var status_vbox: VBoxContainer = VBoxContainer.new()
	status_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	status_vbox.add_theme_constant_override(&"separation", 4)
	row.add_child(status_vbox)

	var badge_text: String = "DISCOVERED" if discovered else ("PREVIEW" if _show_all_spoilers else "LOCKED")
	var badge_col: Color = UiTheme.EMERALD_MAIN if discovered else (UiTheme.AMBER_MAIN if _show_all_spoilers else Color(0.42, 0.36, 0.30, 1.0))
	var badge_lbl: Label = Label.new()
	badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_lbl.text = badge_text
	badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiTheme.style_label(badge_lbl, 14, badge_col, 0)
	status_vbox.add_child(badge_lbl)

	if not revealed and not recipe.almanac_hint.is_empty():
		var hint_lbl: Label = Label.new()
		hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hint_lbl.text = recipe.almanac_hint
		hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint_lbl.clip_text = true
		hint_lbl.custom_minimum_size = Vector2(220.0, 36.0)
		UiTheme.style_label(hint_lbl, 12, UiTheme.INK_MUTED, 0)
		status_vbox.add_child(hint_lbl)
	elif res_plant != null:
		var tier_lbl: Label = Label.new()
		tier_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tier_lbl.text = "Tier %d  •  HP %.0f" % [res_plant.tier, res_plant.max_hp]
		tier_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UiTheme.style_label(tier_lbl, 13, UiTheme.INK_MUTED, 0)
		status_vbox.add_child(tier_lbl)

	return card


func _render_fusion_detail(recipe: FusionRecipe) -> void:
	var discovered: bool = UiTheme.reg_is_fusion_discovered(self, recipe.id)
	var revealed: bool = discovered or _show_all_spoilers
	var base_plant: PlantData = UiTheme.reg_get_plant(self, recipe.base_plant_id)
	var cat_plant: PlantData = UiTheme.reg_get_plant(self, recipe.catalyst_plant_id)
	var res_plant: PlantData = UiTheme.reg_get_plant(self, recipe.result_plant_id)

	var header_lbl: Label = Label.new()
	header_lbl.text = (res_plant.display_name if res_plant != null else recipe.result_plant_id) if revealed else "UNDISCOVERED FUSION"
	UiTheme.style_label(header_lbl, 30, UiTheme.INK_DARK, 0)
	_detail_container.add_child(header_lbl)

	var status_row: HFlowContainer = HFlowContainer.new()
	status_row.add_theme_constant_override(&"h_separation", 8)
	status_row.add_theme_constant_override(&"v_separation", 6)
	_detail_container.add_child(status_row)

	var status_text: String = "DISCOVERED" if discovered else ("SPOILER PREVIEW" if _show_all_spoilers else "LOCKED")
	var status_col: Color = UiTheme.EMERALD_MAIN if discovered else (UiTheme.AMBER_MAIN if _show_all_spoilers else Color(0.45, 0.36, 0.30, 1.0))
	status_row.add_child(_make_pill_tag(status_text, status_col))
	status_row.add_child(_make_pill_tag("Symmetric (Either Order)" if recipe.is_symmetric else "Directional Order", Color(0.24, 0.42, 0.60, 1.0)))
	status_row.add_child(_make_pill_tag("Unlocks Lv %d" % recipe.unlock_level, UiTheme.WOOD_MID))
	if res_plant != null:
		status_row.add_child(_make_pill_tag("Tier %d Hybrid" % res_plant.tier, UiTheme.HYBRID_PURPLE if res_plant.tier >= 2 else Color(0.74, 0.45, 0.06, 1.0)))

	# Large clickable equation showcase
	var eq_panel: PanelContainer = PanelContainer.new()
	eq_panel.add_theme_stylebox_override(&"panel", UiTheme.make_panel_style(UiTheme.PARCHMENT_BG, UiTheme.GOLD_TRIM, 2, 12, 2, 14, 14))
	_detail_container.add_child(eq_panel)

	var eq_row: HBoxContainer = HBoxContainer.new()
	eq_row.alignment = BoxContainer.ALIGNMENT_CENTER
	eq_row.add_theme_constant_override(&"separation", 14)
	eq_panel.add_child(eq_row)

	eq_row.add_child(_make_clickable_plant_slot(recipe.base_plant_id, base_plant.display_name if base_plant != null else recipe.base_plant_id, false))
	eq_row.add_child(_make_operator_label("+", 34))
	eq_row.add_child(_make_clickable_plant_slot(recipe.catalyst_plant_id, cat_plant.display_name if cat_plant != null else recipe.catalyst_plant_id, false))
	eq_row.add_child(_make_operator_label("=", 34))
	var res_name: String = (res_plant.display_name if res_plant != null else recipe.result_plant_id) if revealed else "???"
	eq_row.add_child(_make_clickable_plant_slot(recipe.result_plant_id, res_name, not revealed))

	# HP Inheritance & Fusion Catalyst Event Rules
	var rules_panel: PanelContainer = PanelContainer.new()
	rules_panel.add_theme_stylebox_override(&"panel", UiTheme.make_panel_style(Color(0.94, 0.91, 0.80, 1.0), UiTheme.PARCHMENT_DARK, 2, 10, 0, 14, 10))
	_detail_container.add_child(rules_panel)

	var rules_vbox: VBoxContainer = VBoxContainer.new()
	rules_vbox.add_theme_constant_override(&"separation", 6)
	rules_panel.add_child(rules_vbox)

	var hp_rule_lbl: Label = Label.new()
	hp_rule_lbl.text = "HP Inheritance: %s — %s" % [
		FusionRecipe.mode_to_string(recipe.hp_inheritance_mode),
		_describe_hp_inheritance(recipe.hp_inheritance_mode),
	]
	hp_rule_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiTheme.style_label(hp_rule_lbl, 16, UiTheme.INK_DARK, 0)
	rules_vbox.add_child(hp_rule_lbl)

	var event_lbl: Label = Label.new()
	event_lbl.text = "On-Fuse Event: %s" % _describe_fuse_event(recipe.on_fuse_event, recipe.fusion_bonus_hp)
	event_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiTheme.style_label(event_lbl, 16, UiTheme.CRIMSON_MAIN if not recipe.on_fuse_event.is_empty() else UiTheme.INK_MUTED, 0)
	rules_vbox.add_child(event_lbl)

	# Hint
	if not recipe.almanac_hint.is_empty():
		var hint_lbl: Label = Label.new()
		hint_lbl.text = "Almanac Hint: %s" % recipe.almanac_hint
		hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UiTheme.style_label(hint_lbl, 16, UiTheme.INK_MUTED, 0)
		_detail_container.add_child(hint_lbl)

	# Revealed result stats & description
	if revealed and res_plant != null:
		_add_plant_stats_grid(_detail_container, res_plant)
		if not res_plant.description.is_empty():
			var desc_lbl: Label = Label.new()
			desc_lbl.text = res_plant.description
			desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			UiTheme.style_label(desc_lbl, 16, UiTheme.INK_DARK, 0)
			_detail_container.add_child(desc_lbl)
	else:
		var locked_note: Label = Label.new()
		locked_note.text = "Fuse these two plants on the lawn to unlock the full hybrid entry (or enable 'Show All Recipes' above)."
		locked_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UiTheme.style_label(locked_note, 16, UiTheme.INK_MUTED, 0)
		_detail_container.add_child(locked_note)


# ------------------------------------------------------------------------------
# TAB 2: PLANTS
# ------------------------------------------------------------------------------

func _build_plants_tab() -> void:
	var all_plants: Array[PlantData] = UiTheme.reg_get_all_plants(self)
	_listed_item_count = all_plants.size()
	if all_plants.is_empty():
		return

	var ordered: Array[PlantData] = []
	for p: PlantData in UiTheme.reg_get_base_plants(self):
		ordered.append(p)
	for p: PlantData in UiTheme.reg_get_hybrid_plants(self):
		ordered.append(p)

	var selected_plant: PlantData = UiTheme.reg_get_plant(self, _selected_id) if not _selected_id.is_empty() else null
	if selected_plant == null:
		selected_plant = ordered[0]
	_selected_id = selected_plant.id

	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override(&"h_separation", 10)
	grid.add_theme_constant_override(&"v_separation", 10)
	_list_container.add_child(grid)

	for plant: PlantData in ordered:
		var is_sel: bool = plant.id == selected_plant.id
		grid.add_child(_create_plant_grid_card(plant, is_sel))

	_render_plant_detail(selected_plant)


func _create_plant_grid_card(plant: PlantData, is_selected: bool) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var is_hyb: bool = plant.is_hybrid or plant.tier > 0
	var border: Color = UiTheme.EMERALD_MAIN if is_selected else (UiTheme.HYBRID_GOLD if is_hyb else UiTheme.PARCHMENT_DARK)
	var bg: Color = Color(1.0, 0.98, 0.84, 1.0) if is_selected else UiTheme.PARCHMENT_CARD
	card.add_theme_stylebox_override(&"panel", UiTheme.make_panel_style(bg, border, 3 if is_selected else 2, 12, 2, 8, 8))

	var btn: Button = Button.new()
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.custom_minimum_size = Vector2(0.0, 134.0)
	var pid: String = plant.id
	btn.pressed.connect(func() -> void:
		UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
		_selected_id = pid
		_rebuild_active_tab()
	)
	card.add_child(btn)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override(&"separation", 4)
	btn.add_child(vbox)

	var icon: TextureRect = TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = UiTheme.get_plant_icon(plant.id, 72)
	icon.custom_minimum_size = Vector2(68.0, 68.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(icon)

	var name_lbl: Label = Label.new()
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.text = plant.display_name
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UiTheme.style_label(name_lbl, 15, UiTheme.INK_DARK, 0)
	vbox.add_child(name_lbl)

	var sub_lbl: Label = Label.new()
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_lbl.text = ("Tier %d • %d Sun" % [plant.tier, plant.sun_cost]) if is_hyb else ("Base • %d Sun" % plant.sun_cost)
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(sub_lbl, 12, UiTheme.AMBER_MAIN if is_hyb else UiTheme.INK_MUTED, 0)
	vbox.add_child(sub_lbl)

	return card


func _render_plant_detail(plant: PlantData) -> void:
	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override(&"separation", 16)
	_detail_container.add_child(top_row)

	var icon_box: PanelContainer = PanelContainer.new()
	icon_box.add_theme_stylebox_override(&"panel", UiTheme.make_panel_style(UiTheme.PARCHMENT_BG, UiTheme.GOLD_TRIM, 3, 14, 2, 10, 10))
	top_row.add_child(icon_box)

	var big_icon: TextureRect = TextureRect.new()
	big_icon.texture = UiTheme.get_plant_icon(plant.id, 112)
	big_icon.custom_minimum_size = Vector2(104.0, 104.0)
	big_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_box.add_child(big_icon)

	var title_vbox: VBoxContainer = VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	title_vbox.add_theme_constant_override(&"separation", 6)
	top_row.add_child(title_vbox)

	var name_lbl: Label = Label.new()
	name_lbl.text = plant.display_name
	UiTheme.style_label(name_lbl, 28, UiTheme.INK_DARK, 0)
	title_vbox.add_child(name_lbl)

	var tags_flow: HFlowContainer = HFlowContainer.new()
	tags_flow.add_theme_constant_override(&"h_separation", 6)
	tags_flow.add_theme_constant_override(&"v_separation", 4)
	title_vbox.add_child(tags_flow)

	if plant.is_hybrid or plant.tier > 0:
		tags_flow.add_child(_make_pill_tag("Tier %d Fusion Hybrid" % plant.tier, UiTheme.HYBRID_PURPLE if plant.tier >= 2 else Color(0.74, 0.45, 0.06, 1.0)))
	else:
		tags_flow.add_child(_make_pill_tag("Base Seed Plant", UiTheme.EMERALD_MAIN))

	for tag: String in plant.tags:
		tags_flow.add_child(_make_pill_tag(UiTheme.format_identifier(tag), UiTheme.WOOD_LIGHT))

	if not plant.description.is_empty():
		var desc_lbl: Label = Label.new()
		desc_lbl.text = plant.description
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UiTheme.style_label(desc_lbl, 16, UiTheme.INK_DARK, 0)
		_detail_container.add_child(desc_lbl)

	_add_plant_stats_grid(_detail_container, plant)

	# Behaviors Chips
	var beh_title: Label = Label.new()
	beh_title.text = "Behaviors"
	UiTheme.style_label(beh_title, 18, UiTheme.INK_DARK, 0)
	_detail_container.add_child(beh_title)

	var beh_flow: HFlowContainer = HFlowContainer.new()
	beh_flow.add_theme_constant_override(&"h_separation", 6)
	beh_flow.add_theme_constant_override(&"v_separation", 6)
	_detail_container.add_child(beh_flow)
	for beh: String in plant.behaviors:
		beh_flow.add_child(_make_pill_tag(UiTheme.format_identifier(beh), Color(0.22, 0.45, 0.32, 1.0)))

	# Clickable Recipes using this plant (via FusionRegistry.get_recipes_for_plant)
	var related_recipes: Array[FusionRecipe] = UiTheme.reg_get_recipes_for_plant(self, plant.id)
	var rec_header: Label = Label.new()
	rec_header.text = "Fusion Recipes (%d)" % related_recipes.size()
	UiTheme.style_label(rec_header, 18, UiTheme.INK_DARK, 0)
	_detail_container.add_child(rec_header)

	if related_recipes.is_empty():
		var none_lbl: Label = Label.new()
		none_lbl.text = "No fusion recipes reference this plant."
		UiTheme.style_label(none_lbl, 15, UiTheme.INK_MUTED, 0)
		_detail_container.add_child(none_lbl)
	else:
		for recipe: FusionRecipe in related_recipes:
			var bp: PlantData = UiTheme.reg_get_plant(self, recipe.base_plant_id)
			var cp: PlantData = UiTheme.reg_get_plant(self, recipe.catalyst_plant_id)
			var rp: PlantData = UiTheme.reg_get_plant(self, recipe.result_plant_id)
			var unlocked: bool = UiTheme.reg_is_fusion_discovered(self, recipe.id) or _show_all_spoilers
			var res_text: String = (rp.display_name if rp != null else recipe.result_plant_id) if unlocked else "???"
			var rec_btn: Button = Button.new()
			rec_btn.text = "%s  +  %s  =  %s" % [
				bp.display_name if bp != null else recipe.base_plant_id,
				cp.display_name if cp != null else recipe.catalyst_plant_id,
				res_text,
			]
			rec_btn.custom_minimum_size = Vector2(0.0, 48.0)
			rec_btn.focus_mode = Control.FOCUS_NONE
			rec_btn.mouse_filter = Control.MOUSE_FILTER_PASS
			UiTheme.style_button(rec_btn, UiTheme.WOOD_MID, UiTheme.GOLD_TRIM, Color.WHITE, 10, 16)
			var target_rec_id: String = recipe.id
			rec_btn.pressed.connect(func() -> void:
				UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
				set_active_tab("fusions", target_rec_id)
			)
			_detail_container.add_child(rec_btn)


# ------------------------------------------------------------------------------
# TAB 3: ZOMBIES
# ------------------------------------------------------------------------------

func set_zombie_filter(filter_name: String) -> void:
	var norm: String = filter_name.to_lower().strip_edges()
	if norm != "all" and norm != "classic" and norm != "hybrid":
		norm = "all"
	_zombie_filter = norm
	if _ui_built and _active_tab == "zombies":
		_rebuild_active_tab()


func get_zombie_filter() -> String:
	return _zombie_filter


func _build_zombies_tab() -> void:
	var all_zombies: Array[ZombieData] = UiTheme.reg_get_all_zombies(self)
	var zombies: Array[ZombieData] = []
	for z: ZombieData in all_zombies:
		if _zombie_filter == "hybrid" and not z.is_hybrid:
			continue
		if _zombie_filter == "classic" and z.is_hybrid:
			continue
		zombies.append(z)
	_listed_item_count = zombies.size()

	# Filter strip (All / Classic / Hybrid) for browsing expanded Day 1-9 zombie roster
	var filter_row: HBoxContainer = HBoxContainer.new()
	filter_row.name = "ZombieFilterRow"
	filter_row.add_theme_constant_override(&"separation", 8)
	_list_container.add_child(filter_row)

	var classic_cnt: int = 0
	var hybrid_cnt: int = 0
	for zc: ZombieData in all_zombies:
		if zc.is_hybrid:
			hybrid_cnt += 1
		else:
			classic_cnt += 1

	var filter_specs: Array[Array] = [
		["all", "All (%d)" % all_zombies.size()],
		["classic", "Classic (%d)" % classic_cnt],
		["hybrid", "Hybrids (%d)" % hybrid_cnt],
	]
	for spec: Array in filter_specs:
		var f_key: String = str(spec[0])
		var f_lbl: String = str(spec[1])
		var f_btn: Button = Button.new()
		f_btn.name = "ZombieFilter_%s" % f_key
		f_btn.text = f_lbl
		f_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		f_btn.custom_minimum_size = Vector2(0.0, 50.0)
		f_btn.focus_mode = Control.FOCUS_NONE
		var is_active_f: bool = (_zombie_filter == f_key)
		var btn_bg: Color = UiTheme.HYBRID_PURPLE if (is_active_f and f_key == "hybrid") else (UiTheme.EMERALD_MAIN if is_active_f else UiTheme.WOOD_MID)
		UiTheme.style_button(f_btn, btn_bg, UiTheme.GOLD_BRIGHT if is_active_f else UiTheme.GOLD_TRIM, Color.WHITE, 10, 16)
		f_btn.pressed.connect(func() -> void:
			UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
			set_zombie_filter(f_key)
		)
		filter_row.add_child(f_btn)

	if zombies.is_empty():
		return

	var selected_zombie: ZombieData = UiTheme.reg_get_zombie(self, _selected_id) if not _selected_id.is_empty() else null
	if selected_zombie == null or not zombies.has(selected_zombie):
		selected_zombie = zombies[0]
	_selected_id = selected_zombie.id

	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override(&"h_separation", 10)
	grid.add_theme_constant_override(&"v_separation", 10)
	_list_container.add_child(grid)

	for zombie: ZombieData in zombies:
		var is_sel: bool = zombie.id == selected_zombie.id
		grid.add_child(_create_zombie_grid_card(zombie, is_sel))

	_render_zombie_detail(selected_zombie)


func _create_zombie_grid_card(zombie: ZombieData, is_selected: bool) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var border: Color = UiTheme.EMERALD_MAIN if is_selected else (UiTheme.HYBRID_PURPLE if zombie.is_hybrid else UiTheme.PARCHMENT_DARK)
	var bg: Color = Color(1.0, 0.98, 0.84, 1.0) if is_selected else UiTheme.PARCHMENT_CARD
	card.add_theme_stylebox_override(&"panel", UiTheme.make_panel_style(bg, border, 3 if is_selected else 2, 12, 2, 10, 8))

	var btn: Button = Button.new()
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.custom_minimum_size = Vector2(0.0, 96.0)
	var zid: String = zombie.id
	btn.pressed.connect(func() -> void:
		UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
		_selected_id = zid
		_rebuild_active_tab()
	)
	card.add_child(btn)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.add_theme_constant_override(&"separation", 10)
	btn.add_child(hbox)

	var icon: TextureRect = TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = UiTheme.get_zombie_icon(zombie.id, 72)
	icon.custom_minimum_size = Vector2(68.0, 68.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(icon)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override(&"separation", 3)
	hbox.add_child(vbox)

	var name_lbl: Label = Label.new()
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.text = zombie.display_name
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UiTheme.style_label(name_lbl, 17, UiTheme.INK_DARK, 0)
	vbox.add_child(name_lbl)

	var hp_lbl: Label = Label.new()
	hp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_lbl.text = "HP %.0f + %.0f Armor" % [zombie.max_hp, zombie.armor_hp + zombie.second_armor_hp]
	UiTheme.style_label(hp_lbl, 13, UiTheme.INK_MUTED, 0)
	vbox.add_child(hp_lbl)

	var type_lbl: Label = Label.new()
	type_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	type_lbl.text = "HYBRID ZOMBIE" if zombie.is_hybrid else ("Speed %.2f c/s" % zombie.move_speed)
	UiTheme.style_label(type_lbl, 12, UiTheme.HYBRID_PURPLE if zombie.is_hybrid else UiTheme.INK_MUTED, 0)
	vbox.add_child(type_lbl)

	return card


func _render_zombie_detail(zombie: ZombieData) -> void:
	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override(&"separation", 16)
	_detail_container.add_child(top_row)

	var icon_box: PanelContainer = PanelContainer.new()
	var icon_border: Color = UiTheme.HYBRID_PURPLE if zombie.is_hybrid else UiTheme.GOLD_TRIM
	icon_box.add_theme_stylebox_override(&"panel", UiTheme.make_panel_style(UiTheme.PARCHMENT_BG, icon_border, 3, 14, 2, 10, 10))
	top_row.add_child(icon_box)

	var big_icon: TextureRect = TextureRect.new()
	big_icon.texture = UiTheme.get_zombie_icon(zombie.id, 112)
	big_icon.custom_minimum_size = Vector2(104.0, 104.0)
	big_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_box.add_child(big_icon)

	var title_vbox: VBoxContainer = VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	title_vbox.add_theme_constant_override(&"separation", 6)
	top_row.add_child(title_vbox)

	var name_lbl: Label = Label.new()
	name_lbl.text = zombie.display_name
	UiTheme.style_label(name_lbl, 28, UiTheme.INK_DARK, 0)
	title_vbox.add_child(name_lbl)

	var tags_flow: HFlowContainer = HFlowContainer.new()
	tags_flow.add_theme_constant_override(&"h_separation", 6)
	tags_flow.add_theme_constant_override(&"v_separation", 4)
	title_vbox.add_child(tags_flow)
	if zombie.is_hybrid:
		tags_flow.add_child(_make_pill_tag("HYBRID ZOMBIE", UiTheme.HYBRID_PURPLE))
	else:
		tags_flow.add_child(_make_pill_tag("Standard Zombie", UiTheme.WOOD_MID))
	if zombie.armor_hp > 0.0:
		tags_flow.add_child(_make_pill_tag("Armor: %s" % UiTheme.format_identifier(zombie.armor_type), Color(0.32, 0.42, 0.52, 1.0)))
	if zombie.second_armor_hp > 0.0:
		tags_flow.add_child(_make_pill_tag("Shield: %s" % UiTheme.format_identifier(zombie.second_armor_type), Color(0.34, 0.36, 0.56, 1.0)))
	if zombie.has_tag("elite"):
		tags_flow.add_child(_make_pill_tag("ELITE", UiTheme.CRIMSON_MAIN))

	# Visual Fusion Lineage Card for Hybrid Zombies (Zombie + Plant = Hybrid Zombie)
	if zombie.is_hybrid and zombie.fusion_parents.size() >= 2:
		var lin_panel: PanelContainer = PanelContainer.new()
		lin_panel.name = "ZombieLineagePanel"
		lin_panel.add_theme_stylebox_override(&"panel", UiTheme.make_panel_style(Color(0.95, 0.90, 0.99, 1.0), UiTheme.HYBRID_PURPLE, 2, 12, 2, 12, 10))
		_detail_container.add_child(lin_panel)

		var lin_vbox: VBoxContainer = VBoxContainer.new()
		lin_vbox.add_theme_constant_override(&"separation", 6)
		lin_panel.add_child(lin_vbox)

		var lin_title: Label = Label.new()
		lin_title.text = "ZOMBIE FUSION LINEAGE"
		UiTheme.style_label(lin_title, 13, UiTheme.HYBRID_PURPLE, 0)
		lin_vbox.add_child(lin_title)

		var lin_row: HBoxContainer = HBoxContainer.new()
		lin_row.alignment = BoxContainer.ALIGNMENT_CENTER
		lin_row.add_theme_constant_override(&"separation", 10)
		lin_vbox.add_child(lin_row)

		for p_i: int in range(zombie.fusion_parents.size()):
			if p_i > 0:
				lin_row.add_child(_make_operator_label("+", 24))
			var par_id: String = zombie.fusion_parents[p_i]
			lin_row.add_child(_make_lineage_entity_badge(par_id))
		lin_row.add_child(_make_operator_label("=", 24))
		lin_row.add_child(_make_lineage_entity_badge(zombie.id))

	if not zombie.description.is_empty():
		var desc_lbl: Label = Label.new()
		desc_lbl.text = zombie.description
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UiTheme.style_label(desc_lbl, 16, UiTheme.INK_DARK, 0)
		_detail_container.add_child(desc_lbl)

	var stats_grid: GridContainer = GridContainer.new()
	stats_grid.columns = 2
	stats_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_grid.add_theme_constant_override(&"h_separation", 10)
	stats_grid.add_theme_constant_override(&"v_separation", 8)
	_detail_container.add_child(stats_grid)

	stats_grid.add_child(_make_stat_tile("Body HP", "%.0f" % zombie.max_hp))
	var armor_str: String = "%.0f (%s)" % [zombie.armor_hp, UiTheme.format_identifier(zombie.armor_type)] if zombie.armor_hp > 0.0 else "None"
	if zombie.second_armor_hp > 0.0:
		armor_str += " + %.0f" % zombie.second_armor_hp
	stats_grid.add_child(_make_stat_tile("Armor HP", armor_str))
	stats_grid.add_child(_make_stat_tile("Total Effective HP", "%.0f" % zombie.get_total_effective_hp()))
	stats_grid.add_child(_make_stat_tile("Move Speed", "%.3f cells/s" % zombie.move_speed))
	stats_grid.add_child(_make_stat_tile("Bite DPS", "%.1f /s" % zombie.dps))
	stats_grid.add_child(_make_stat_tile("Threat / Min Wave", "%d pts • Wave %d+" % [zombie.threat_cost, zombie.min_wave]))

	var ab_title: Label = Label.new()
	ab_title.text = "Abilities"
	UiTheme.style_label(ab_title, 18, UiTheme.INK_DARK, 0)
	_detail_container.add_child(ab_title)

	var ab_flow: HFlowContainer = HFlowContainer.new()
	ab_flow.add_theme_constant_override(&"h_separation", 6)
	ab_flow.add_theme_constant_override(&"v_separation", 6)
	_detail_container.add_child(ab_flow)

	for ability: String in zombie.abilities:
		ab_flow.add_child(_make_pill_tag(UiTheme.format_identifier(ability), Color(0.45, 0.24, 0.24, 1.0)))

	var cherry_mult_raw: Variant = zombie.get_ability_param("armor_absorb", "cherry_damage_mult", null)
	if cherry_mult_raw is float:
		var mult_f: float = cherry_mult_raw as float
		if mult_f < 1.0:
			ab_flow.add_child(_make_pill_tag("Cherry Damage x%.2f" % mult_f, UiTheme.CRIMSON_MAIN))
	elif cherry_mult_raw is int:
		var mult_i: float = float(cherry_mult_raw as int)
		if mult_i < 1.0:
			ab_flow.add_child(_make_pill_tag("Cherry Damage x%.2f" % mult_i, UiTheme.CRIMSON_MAIN))


# ------------------------------------------------------------------------------
# Shared Inspector Widgets
# ------------------------------------------------------------------------------

func _add_plant_stats_grid(parent_box: VBoxContainer, plant: PlantData) -> void:
	var stats_grid: GridContainer = GridContainer.new()
	stats_grid.columns = 2
	stats_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_grid.add_theme_constant_override(&"h_separation", 10)
	stats_grid.add_theme_constant_override(&"v_separation", 8)
	parent_box.add_child(stats_grid)

	stats_grid.add_child(_make_stat_tile("Sun Cost", "%d Sun" % plant.sun_cost))
	stats_grid.add_child(_make_stat_tile("Recharge (CD)", "%.1fs" % plant.cooldown if plant.cooldown > 0.0 else "Fusion Only"))
	stats_grid.add_child(_make_stat_tile("Max HP", "%.0f" % plant.max_hp))
	stats_grid.add_child(_make_stat_tile("Attack Rate", "Every %.2fs" % plant.attack_rate if plant.attack_rate > 0.0 else "Passive / Instant"))

	var proj: ProjectileData = UiTheme.reg_get_projectile(self, plant.projectile_id) if not plant.projectile_id.is_empty() else null
	var shots_raw: Variant = plant.get_behavior_param("shoot_projectile", "shots_per_volley", 1)
	var shots_per_volley: int = 1
	if shots_raw is int:
		var si: int = shots_raw
		shots_per_volley = maxi(1, si)
	elif shots_raw is float:
		var sf: float = shots_raw
		shots_per_volley = maxi(1, int(sf))
	var sec_id: String = str(plant.get_behavior_param("shoot_projectile", "secondary_projectile_id", ""))
	var sec_proj: ProjectileData = UiTheme.reg_get_projectile(self, sec_id) if not sec_id.is_empty() else null
	var has_blast: bool = (
		plant.has_behavior("armed_landmine")
		or plant.has_behavior("explode_on_death")
		or plant.has_behavior("instant_explode")
	)

	var dmg_text: String = "None"
	if proj != null:
		if shots_per_volley > 1 and sec_proj != null:
			dmg_text = "%.0f x%d + %.0f Bomb" % [proj.damage, shots_per_volley, sec_proj.damage]
		elif shots_per_volley > 1:
			dmg_text = "%.0f x%d (%s)" % [proj.damage, shots_per_volley, proj.display_name]
		elif has_blast and plant.damage > 0.0 and not is_equal_approx(proj.damage, plant.damage):
			dmg_text = "%.0f proj / %.0f blast" % [proj.damage, plant.damage]
		elif sec_proj != null:
			dmg_text = "%.0f + %.0f Bomb" % [proj.damage, sec_proj.damage]
		else:
			dmg_text = "%.0f (%s)" % [proj.damage, proj.display_name]
	elif plant.damage > 0.0:
		dmg_text = "%.0f" % plant.damage
	stats_grid.add_child(_make_stat_tile("Damage", dmg_text))

	var proj_str: String = proj.display_name if proj != null else "None"
	if proj != null and proj.max_hits < 0 and proj.splash_radius_cells > 0.0:
		proj_str += " (Piercing Splash)"
	elif proj != null and proj.max_hits < 0:
		proj_str += " (Piercing)"
	elif proj != null and proj.splash_radius_cells > 0.0:
		proj_str += " (Splash)"
	stats_grid.add_child(_make_stat_tile("Projectile", proj_str))


func _make_stat_tile(label_text: String, value_text: String) -> PanelContainer:
	var tile: PanelContainer = PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.add_theme_stylebox_override(&"panel", UiTheme.make_panel_style(UiTheme.PARCHMENT_BG, UiTheme.PARCHMENT_DARK, 2, 10, 0, 10, 7))
	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 2)
	tile.add_child(vb)

	var k_lbl: Label = Label.new()
	k_lbl.text = label_text.to_upper()
	UiTheme.style_label(k_lbl, 11, UiTheme.INK_MUTED, 0)
	vb.add_child(k_lbl)

	var v_lbl: Label = Label.new()
	v_lbl.text = value_text
	v_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiTheme.style_label(v_lbl, 17, UiTheme.INK_DARK, 0)
	vb.add_child(v_lbl)
	return tile


func _make_pill_tag(text: String, bg_color: Color) -> PanelContainer:
	var pill: PanelContainer = PanelContainer.new()
	pill.add_theme_stylebox_override(&"panel", UiTheme.make_panel_style(bg_color, UiTheme.GOLD_TRIM, 1, 8, 0, 9, 3))
	var lbl: Label = Label.new()
	lbl.text = text
	UiTheme.style_label(lbl, 13, Color.WHITE, 1)
	pill.add_child(lbl)
	return pill


func _make_mini_plant_badge(plant_id: String, label_text: String, silhouette: bool) -> VBoxContainer:
	var vb: VBoxContainer = VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.custom_minimum_size = Vector2(114.0, 76.0)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override(&"separation", 2)

	var icon: TextureRect = TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = UiTheme.get_plant_icon(plant_id, 64)
	icon.custom_minimum_size = Vector2(52.0, 52.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if silhouette:
		icon.modulate = Color(0.08, 0.08, 0.10, 0.90)
	vb.add_child(icon)

	var lbl: Label = Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = label_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UiTheme.style_label(lbl, 12, UiTheme.INK_MUTED if silhouette else UiTheme.INK_DARK, 0)
	vb.add_child(lbl)
	return vb


func _make_clickable_plant_slot(plant_id: String, label_text: String, silhouette: bool) -> Button:
	var btn: Button = Button.new()
	btn.custom_minimum_size = Vector2(142.0, 118.0)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.disabled = silhouette
	UiTheme.style_button(btn, UiTheme.PARCHMENT_CARD, UiTheme.GOLD_TRIM, UiTheme.INK_DARK, 12, 13)
	if not silhouette:
		var target_pid: String = plant_id
		btn.pressed.connect(func() -> void:
			UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
			set_active_tab("plants", target_pid)
		)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override(&"separation", 4)
	btn.add_child(vb)

	var icon: TextureRect = TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = UiTheme.get_plant_icon(plant_id, 80)
	icon.custom_minimum_size = Vector2(72.0, 72.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if silhouette:
		icon.modulate = Color(0.07, 0.07, 0.09, 0.92)
	vb.add_child(icon)

	var lbl: Label = Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = label_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UiTheme.style_label(lbl, 13, UiTheme.INK_MUTED if silhouette else UiTheme.INK_DARK, 0)
	vb.add_child(lbl)
	return btn


func _make_operator_label(symbol: String, font_size: int = 24) -> Label:
	var lbl: Label = Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = symbol
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(lbl, font_size, UiTheme.WOOD_MID, 0)
	return lbl


func _make_lineage_entity_badge(entity_id: String) -> Button:
	var p_data: PlantData = UiTheme.reg_get_plant(self, entity_id)
	var z_data: ZombieData = UiTheme.reg_get_zombie(self, entity_id)
	var is_plant: bool = (p_data != null)
	var disp: String = p_data.display_name if p_data != null else (z_data.display_name if z_data != null else UiTheme.format_identifier(entity_id))

	var btn: Button = Button.new()
	btn.custom_minimum_size = Vector2(118.0, 96.0)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	UiTheme.style_button(btn, UiTheme.PARCHMENT_CARD, UiTheme.HYBRID_PURPLE if not is_plant else UiTheme.GOLD_TRIM, UiTheme.INK_DARK, 10, 12)
	var target_id: String = entity_id
	var target_tab: String = "plants" if is_plant else "zombies"
	btn.pressed.connect(func() -> void:
		UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
		if target_tab == "zombies":
			_zombie_filter = "all"
		set_active_tab(target_tab, target_id)
	)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override(&"separation", 3)
	btn.add_child(vb)

	var icon: TextureRect = TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = UiTheme.get_plant_icon(entity_id, 64) if is_plant else UiTheme.get_zombie_icon(entity_id, 64)
	icon.custom_minimum_size = Vector2(56.0, 56.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(icon)

	var lbl: Label = Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = disp.replace(" Zombie", "")
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UiTheme.style_label(lbl, 11, UiTheme.INK_DARK, 0)
	vb.add_child(lbl)
	return btn


func _describe_hp_inheritance(mode: FusionRecipe.HpInheritanceMode) -> String:
	match mode:
		FusionRecipe.HpInheritanceMode.FULL_HEAL:
			return "Restores fused plant to 100% Max HP."
		FusionRecipe.HpInheritanceMode.PRESERVE_RATIO:
			return "Keeps existing plant's current HP percentage."
		FusionRecipe.HpInheritanceMode.ADDITIVE_DELTA:
			return "Adds Max HP gain onto existing current HP."
		FusionRecipe.HpInheritanceMode.PRESERVE_FLAT:
			return "Retains existing flat HP (clamped to new Max HP)."
		FusionRecipe.HpInheritanceMode.ADDITIVE_CATALYST:
			return "Adds catalyst Max HP onto existing HP."
		_:
			return "Standard fusion HP rule."


func _describe_fuse_event(event_key: String, bonus_hp: float) -> String:
	var desc: String = "Standard fusion transformation."
	match event_key:
		"cherry_explode_1800":
			desc = "Triggers an immediate 1800 dmg 3x3 Cherry Blast when Cherry Bomb is the placed catalyst!"
		"preserve_arm_timer":
			desc = "Preserves remaining landmine arming progress (clamped >= 0.5s) when fusing mines."
		"":
			desc = "Standard fusion transformation."
		_:
			desc = UiTheme.format_identifier(event_key)
	if bonus_hp > 0.0:
		desc += " (+%.0f Bonus HP)" % bonus_hp
	return desc


# ------------------------------------------------------------------------------
# EventBus Signal Handlers
# ------------------------------------------------------------------------------

func _connect_event_bus() -> void:
	if _signals_connected:
		return
	var bus: Node = UiTheme.get_event_bus(self)
	if bus == null:
		return
	_signals_connected = true
	bus.connect(&"fusion_discovered", _on_fusion_discovered)
	bus.connect(&"entity_discovered", _on_entity_discovered)
	bus.connect(&"catalog_reloaded", _on_catalog_reloaded)


func _disconnect_event_bus() -> void:
	if not _signals_connected:
		return
	_signals_connected = false
	var bus: Node = UiTheme.get_event_bus(self)
	if bus == null:
		return
	if bus.is_connected(&"fusion_discovered", _on_fusion_discovered):
		bus.disconnect(&"fusion_discovered", _on_fusion_discovered)
	if bus.is_connected(&"entity_discovered", _on_entity_discovered):
		bus.disconnect(&"entity_discovered", _on_entity_discovered)
	if bus.is_connected(&"catalog_reloaded", _on_catalog_reloaded):
		bus.disconnect(&"catalog_reloaded", _on_catalog_reloaded)


func _on_fusion_discovered(_recipe_id: String, _result_plant_id: String) -> void:
	save_almanac_state()
	_refresh_progress_header()
	if visible:
		_rebuild_active_tab()


func _on_entity_discovered(_category: String, _entity_id: String) -> void:
	save_almanac_state()
	if visible:
		_rebuild_active_tab()


func _on_catalog_reloaded(_is_valid: bool, _error_count: int) -> void:
	_refresh_progress_header()
	if visible:
		_rebuild_active_tab()
