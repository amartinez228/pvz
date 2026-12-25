class_name PlantFoodTray
extends PanelContainer

## Authentic PvZ2 Bottom-Left Plant Food holder (4 glowing emerald leaf slots in 2x2 grid).
## Supports BOTH Tap-to-Select (EventBus.plant_food_selected) AND Continuous Drag-and-Drop
## (EventBus.plant_food_drag_started / moved / ended) with full iOS & Windows pointer safety.

const DRAG_SLOP_PX: float = 10.0
const MAX_SLOTS: int = 4

var _current_count: int = 0
var _max_count: int = MAX_SLOTS
var _is_selected: bool = false
var _input_blocked: bool = false
var _press_active: bool = false
var _drag_active: bool = false
var _is_touch_pointer: bool = false
var _active_pointer_index: int = -1
var _press_local_pos: Vector2 = Vector2.ZERO
var _last_viewport_pos: Vector2 = Vector2.ZERO
var _ui_built: bool = false

var _style_normal: StyleBoxFlat = null
var _style_selected: StyleBoxFlat = null
var _style_empty: StyleBoxFlat = null
var _slot_filled_style: StyleBoxFlat = null
var _slot_empty_style: StyleBoxFlat = null

var _count_label: Label = null
var _slot_panels: Array[PanelContainer] = []
var _slot_icons: Array[TextureRect] = []
var _pulse_tween: Tween = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_ui_built()
	_refresh_visuals()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			cancel_active_drag()
		NOTIFICATION_EXIT_TREE:
			cancel_active_drag()
			_stop_selection_pulse()
		NOTIFICATION_VISIBILITY_CHANGED:
			if not is_visible_in_tree():
				cancel_active_drag()


func set_input_blocked(blocked: bool) -> void:
	_input_blocked = blocked
	if blocked:
		cancel_active_drag()
		set_selected(false)


func set_plant_food_count(current_count: int, max_count: int = MAX_SLOTS, animate: bool = true) -> void:
	var prev_count: int = _current_count
	_max_count = clampi(max_count, 1, MAX_SLOTS)
	_current_count = clampi(current_count, 0, _max_count)
	_ensure_ui_built()
	if _current_count <= 0:
		cancel_active_drag()
		_is_selected = false
		_stop_selection_pulse()
	_refresh_visuals()

	if animate and _current_count > prev_count and is_inside_tree():
		var idx: int = clampi(_current_count - 1, 0, _slot_panels.size() - 1)
		var slot: PanelContainer = _slot_panels[idx]
		if is_instance_valid(slot):
			slot.pivot_offset = slot.size * 0.5
			var tw: Tween = create_tween()
			tw.set_trans(Tween.TRANS_BACK)
			tw.set_ease(Tween.EASE_OUT)
			tw.tween_property(slot, ^"scale", Vector2(1.22, 1.22), 0.12)
			tw.tween_property(slot, ^"scale", Vector2.ONE, 0.16)


func set_selected(selected: bool) -> void:
	var next_sel: bool = selected and _current_count > 0 and not _input_blocked
	var was_selected: bool = _is_selected
	_is_selected = next_sel
	if not _is_selected:
		_stop_selection_pulse()
	elif not was_selected:
		_update_selection_pulse()
	_refresh_visuals()


func is_pulse_active() -> bool:
	return _pulse_tween != null and _pulse_tween.is_valid()


func is_press_active() -> bool:
	return _press_active


func get_count() -> int:
	return _current_count


func get_max_count() -> int:
	return _max_count


func is_selected() -> bool:
	return _is_selected


func is_dragging() -> bool:
	return _drag_active


func can_activate() -> bool:
	return _current_count > 0 and not _is_paused() and not _input_blocked


func get_tray_center_viewport() -> Vector2:
	if not is_inside_tree():
		return Vector2(114.0, 956.0)
	var half: Vector2 = size * 0.5
	if half.x <= 1.0 or half.y <= 1.0:
		half = custom_minimum_size * 0.5
	return get_global_transform_with_canvas() * half


func play_activated_flash() -> void:
	if not is_inside_tree():
		return
	var tw: Tween = create_tween()
	tw.tween_property(self, ^"modulate", Color(1.35, 1.55, 1.25, 1.0), 0.08)
	tw.tween_property(self, ^"modulate", Color.WHITE, 0.22)


func cancel_active_drag() -> void:
	if _drag_active:
		var ptr_idx: int = _active_pointer_index
		var last_pos: Vector2 = _last_viewport_pos
		_reset_pointer_state()
		_refresh_visuals()
		UiTheme.emit_bus3(self, &"plant_food_drag_ended", ptr_idx, last_pos, true)
	else:
		_reset_pointer_state()


func _input(event: InputEvent) -> void:
	# Handle native touch events directly so iOS never relies on DEVICE_ID_EMULATION mouse synthesis
	if not is_visible_in_tree() or _is_paused() or _input_blocked:
		return
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var local_pos: Vector2 = _viewport_to_local(st.position)
		if st.pressed and not st.canceled:
			if not _press_active and _is_local_point_inside(local_pos):
				_handle_pointer_press(true, st.index, local_pos)
				get_viewport().set_input_as_handled()
		elif _press_active and _is_touch_pointer and st.index == _active_pointer_index:
			var st_cancelled: bool = st.canceled or _is_ios_cancelled_position(st.position, local_pos)
			_handle_pointer_release(true, st.index, local_pos, st_cancelled)
			get_viewport().set_input_as_handled()
		return

	if event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		if sd.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _press_active and _is_touch_pointer and sd.index == _active_pointer_index:
			var local_drag: Vector2 = _viewport_to_local(sd.position)
			_handle_pointer_move(true, sd.index, local_drag)
			get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if _is_paused() or _input_blocked:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		# Always ignore touch-emulated mouse events so iOS native touch never locks _press_active
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			accept_event()
			var had_gesture: bool = _press_active or _drag_active
			cancel_active_drag()
			if _is_selected:
				set_selected(false)
				UiTheme.emit_bus1(self, &"plant_food_selected", false)
				UiTheme.emit_bus1(self, &"sfx_requested", "ui_cancel")
			elif had_gesture:
				UiTheme.emit_bus1(self, &"sfx_requested", "ui_cancel")
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed and not mb.canceled:
			_handle_pointer_press(false, -1, mb.position)
		else:
			var vp_rel: Vector2 = _local_to_viewport(mb.position)
			var cancelled: bool = mb.canceled or _is_ios_cancelled_position(vp_rel, mb.position)
			_handle_pointer_release(false, -1, mb.position, cancelled)
		return

	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if not _press_active or _is_touch_pointer:
			return
		_handle_pointer_move(false, _active_pointer_index, mm.position)
		return

	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if st.pressed and not st.canceled:
			_handle_pointer_press(true, st.index, st.position)
		else:
			var vp_st: Vector2 = _local_to_viewport(st.position)
			var st_cancelled: bool = st.canceled or _is_ios_cancelled_position(vp_st, st.position)
			_handle_pointer_release(true, st.index, st.position, st_cancelled)
		return

	if event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		if sd.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if not _press_active or not _is_touch_pointer or sd.index != _active_pointer_index:
			return
		_handle_pointer_move(true, sd.index, sd.position)


func _handle_pointer_press(is_touch: bool, pointer_index: int, local_pos: Vector2) -> void:
	accept_event()
	if _press_active:
		return
	if _current_count <= 0 and not _is_selected:
		_play_reject_bump()
		UiTheme.emit_bus1(self, &"sfx_requested", "error")
		return
	_press_active = true
	_drag_active = false
	_is_touch_pointer = is_touch
	_active_pointer_index = pointer_index
	_press_local_pos = local_pos
	_last_viewport_pos = _local_to_viewport(local_pos)


func _handle_pointer_move(is_touch: bool, pointer_index: int, local_pos: Vector2) -> void:
	if not _press_active or _is_touch_pointer != is_touch or _active_pointer_index != pointer_index:
		return
	var vp_pos: Vector2 = _local_to_viewport(local_pos)
	_last_viewport_pos = vp_pos

	if not _drag_active:
		if local_pos.distance_to(_press_local_pos) >= DRAG_SLOP_PX:
			if not can_activate():
				_reset_pointer_state()
				return
			_drag_active = true
			_refresh_visuals()
			UiTheme.emit_bus2(self, &"plant_food_drag_started", pointer_index, vp_pos)
			UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
			accept_event()
		return

	UiTheme.emit_bus2(self, &"plant_food_drag_moved", pointer_index, vp_pos)
	accept_event()


func _handle_pointer_release(is_touch: bool, pointer_index: int, local_pos: Vector2, canceled: bool) -> void:
	if not _press_active or _is_touch_pointer != is_touch or _active_pointer_index != pointer_index:
		return
	accept_event()
	var vp_pos: Vector2 = _local_to_viewport(local_pos)
	var was_dragging: bool = _drag_active
	var release_dist: float = local_pos.distance_to(_press_local_pos) if local_pos.is_finite() else 0.0
	_reset_pointer_state()
	_refresh_visuals()

	if was_dragging:
		UiTheme.emit_bus3(self, &"plant_food_drag_ended", pointer_index, vp_pos, canceled)
		return

	if canceled:
		return

	if release_dist >= DRAG_SLOP_PX:
		if can_activate():
			UiTheme.emit_bus2(self, &"plant_food_drag_started", pointer_index, vp_pos)
			UiTheme.emit_bus3(self, &"plant_food_drag_ended", pointer_index, vp_pos, false)
		return

	if _is_selected:
		UiTheme.emit_bus1(self, &"plant_food_selected", false)
		UiTheme.emit_bus1(self, &"sfx_requested", "ui_cancel")
	elif can_activate():
		UiTheme.emit_bus1(self, &"plant_food_selected", true)
		UiTheme.emit_bus1(self, &"sfx_requested", "ui_click")
	else:
		_play_reject_bump()
		UiTheme.emit_bus1(self, &"sfx_requested", "error")


func _reset_pointer_state() -> void:
	_press_active = false
	_drag_active = false
	_is_touch_pointer = false
	_active_pointer_index = -1


func _local_to_viewport(local_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas() * local_pos


func _viewport_to_local(vp_pos: Vector2) -> Vector2:
	var xform: Transform2D = get_global_transform_with_canvas()
	if is_zero_approx(xform.determinant()):
		return Vector2(-9999.0, -9999.0)
	return xform.affine_inverse() * vp_pos


func _is_local_point_inside(local_pos: Vector2) -> bool:
	if not local_pos.is_finite():
		return false
	var rect_size: Vector2 = size
	if rect_size.x <= 0.0 or rect_size.y <= 0.0:
		rect_size = custom_minimum_size
	return Rect2(Vector2.ZERO, rect_size).has_point(local_pos)


func _is_paused() -> bool:
	if not is_inside_tree():
		return false
	var tree: SceneTree = get_tree()
	return tree != null and tree.paused


func _is_ios_cancelled_position(vp_pos: Vector2, local_pos: Vector2) -> bool:
	if not vp_pos.is_finite() or not local_pos.is_finite():
		return true
	return is_equal_approx(vp_pos.x, -1.0) and is_equal_approx(vp_pos.y, -1.0)


func _play_reject_bump() -> void:
	if not is_inside_tree():
		return
	var tw: Tween = create_tween()
	tw.tween_property(self, ^"modulate", Color(1.0, 0.72, 0.72, 1.0), 0.06)
	tw.tween_property(self, ^"modulate", Color.WHITE, 0.14)


func _stop_selection_pulse() -> void:
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	_pulse_tween = null
	modulate = Color.WHITE


func _update_selection_pulse() -> void:
	_stop_selection_pulse()
	if _is_selected and _current_count > 0 and is_inside_tree():
		_pulse_tween = create_tween()
		_pulse_tween.set_loops()
		_pulse_tween.tween_property(self, ^"modulate", Color(1.16, 1.28, 1.12, 1.0), 0.42)
		_pulse_tween.tween_property(self, ^"modulate", Color.WHITE, 0.42)


func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true

	_style_normal = UiTheme.make_panel_style(Color(0.06, 0.24, 0.13, 0.96), Color(0.28, 0.88, 0.40, 1.0), 3, 16, 6, 8, 8)
	_style_selected = UiTheme.make_panel_style(Color(0.10, 0.38, 0.18, 0.98), Color(0.68, 1.0, 0.36, 1.0), 4, 16, 8, 8, 8)
	_style_empty = UiTheme.make_panel_style(Color(0.09, 0.16, 0.12, 0.92), Color(0.24, 0.42, 0.30, 0.90), 3, 16, 4, 8, 8)
	_slot_filled_style = UiTheme.make_panel_style(Color(0.12, 0.46, 0.20, 0.96), Color(0.56, 1.0, 0.44, 1.0), 2, 11, 2, 4, 4)
	_slot_empty_style = UiTheme.make_panel_style(Color(0.04, 0.11, 0.07, 0.92), Color(0.16, 0.30, 0.20, 0.85), 2, 11, 0, 4, 4)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "PlantFoodLayout"
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override(&"separation", 6)
	add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(header)

	var title_lbl: Label = Label.new()
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.text = "PLANT FOOD"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_label(title_lbl, 13, Color(0.76, 1.0, 0.56, 1.0), 2)
	header.add_child(title_lbl)

	_count_label = Label.new()
	_count_label.name = "CountLabel"
	_count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count_label.text = "0/4"
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiTheme.style_label(_count_label, 14, UiTheme.GOLD_BRIGHT, 2)
	header.add_child(_count_label)

	var grid: GridContainer = GridContainer.new()
	grid.name = "LeafSlotsGrid"
	grid.columns = 2
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override(&"h_separation", 8)
	grid.add_theme_constant_override(&"v_separation", 8)
	vbox.add_child(grid)

	_slot_panels.clear()
	_slot_icons.clear()
	for i: int in range(MAX_SLOTS):
		var slot_panel: PanelContainer = PanelContainer.new()
		slot_panel.name = "LeafSlot_%d" % i
		slot_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.add_child(slot_panel)

		var icon: TextureRect = TextureRect.new()
		icon.name = "LeafIcon"
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot_panel.add_child(icon)

		_slot_panels.append(slot_panel)
		_slot_icons.append(icon)


func _refresh_visuals() -> void:
	if not _ui_built:
		return

	if _is_selected or _drag_active:
		add_theme_stylebox_override(&"panel", _style_selected)
	elif _current_count > 0:
		add_theme_stylebox_override(&"panel", _style_normal)
	else:
		add_theme_stylebox_override(&"panel", _style_empty)

	if _count_label != null:
		_count_label.text = "%d/%d" % [_current_count, _max_count]

	var lit_tex: Texture2D = UiTheme.get_ui_icon("plant_food_leaf", 64)
	var dim_tex: Texture2D = UiTheme.get_plant_food_icon(64, false)

	for i: int in range(_slot_panels.size()):
		var filled: bool = i < _current_count
		var slot_panel: PanelContainer = _slot_panels[i]
		var slot_icon: TextureRect = _slot_icons[i]
		slot_panel.visible = i < _max_count
		slot_panel.add_theme_stylebox_override(&"panel", _slot_filled_style if filled else _slot_empty_style)
		if filled:
			slot_icon.texture = lit_tex
			slot_icon.modulate = Color(1.08, 1.15, 1.05, 1.0) if (_is_selected or _drag_active) else Color.WHITE
		else:
			slot_icon.texture = dim_tex
			slot_icon.modulate = Color(0.55, 0.65, 0.58, 0.45)
	tooltip_text = "Plant Food (%d/%d) — Tap or Drag onto any plant for its Super Ability!" % [_current_count, _max_count]
