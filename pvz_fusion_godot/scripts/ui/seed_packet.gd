class_name SeedPacket
extends PanelContainer

## PvZ2-styled mobile-first Seed Packet card (>= 122x132 logical px touch target).
## Supports BOTH tap-to-select (< 10 px slop) AND continuous drag-and-drop (>= 10 px slop)
## via EventBus.seed_drag_started / seed_drag_moved / seed_drag_ended, working seamlessly
## on both iOS touch and Windows desktop mouse.

const MIN_CARD_SIZE: Vector2 = Vector2(124.0, 136.0)
const DRAG_SLOP_PX: float = 10.0

var _plant_id: String = ""
var _display_name: String = ""
var _sun_cost: int = 0
var _current_sun: int = 0
var _cooldown_remaining: float = 0.0
var _cooldown_total: float = 0.0
var _is_selected: bool = false
var _is_hybrid: bool = false

# Active pointer tracking for tap vs continuous drag
var _press_active: bool = false
var _drag_active: bool = false
var _is_touch_pointer: bool = false
var _active_pointer_index: int = -1
var _press_local_pos: Vector2 = Vector2.ZERO
var _last_viewport_pos: Vector2 = Vector2.ZERO
var _last_native_touch_msec: int = -10000

# Cached styleboxes
var _style_normal: StyleBoxFlat = null
var _style_selected: StyleBoxFlat = null
var _style_disabled: StyleBoxFlat = null
var _cost_pill_ready: StyleBoxFlat = null
var _cost_pill_poor: StyleBoxFlat = null

# Internal visual nodes
var _name_label: Label = null
var _icon_rect: TextureRect = null
var _cost_panel: PanelContainer = null
var _cost_label: Label = null
var _dim_overlay: ColorRect = null
var _cooldown_curtain: ColorRect = null
var _cooldown_label: Label = null
var _selection_glow: Panel = null
var _nodes_built: bool = false


func _ready() -> void:
	custom_minimum_size = MIN_CARD_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	pivot_offset = MIN_CARD_SIZE * 0.5
	_ensure_ui_built()
	_refresh_visuals()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_EXIT_TREE:
			cancel_active_drag()
		NOTIFICATION_VISIBILITY_CHANGED:
			if not is_visible_in_tree():
				cancel_active_drag()


func setup(plant_data: PlantData, current_sun: int = 0) -> void:
	if plant_data != null:
		_plant_id = plant_data.id
		_display_name = plant_data.display_name
		_sun_cost = plant_data.sun_cost
		_cooldown_total = plant_data.cooldown
		_is_hybrid = plant_data.is_hybrid or plant_data.tier > 0
	else:
		_plant_id = ""
		_display_name = "Unknown"
		_sun_cost = 0
		_cooldown_total = 0.0
		_is_hybrid = false
	_current_sun = current_sun
	_cooldown_remaining = 0.0
	_is_selected = false
	_ensure_ui_built()
	_apply_plant_content()
	_refresh_visuals()


func get_plant_id() -> String:
	return _plant_id


func get_sun_cost() -> int:
	return _sun_cost


func get_cooldown_ratio() -> float:
	if _cooldown_total <= 0.0 or _cooldown_remaining <= 0.0:
		return 0.0
	return clampf(_cooldown_remaining / _cooldown_total, 0.0, 1.0)


func is_on_cooldown() -> bool:
	return _cooldown_remaining > 0.001


func is_affordable() -> bool:
	return _current_sun >= _sun_cost


func is_selected() -> bool:
	return _is_selected


func is_dragging() -> bool:
	return _drag_active


func can_activate() -> bool:
	return not _plant_id.is_empty() and is_affordable() and not is_on_cooldown()


func update_sun(current_sun: int) -> void:
	_current_sun = current_sun
	_refresh_visuals()


func update_cooldown(remaining_sec: float, total_sec: float) -> void:
	_cooldown_remaining = maxf(0.0, remaining_sec)
	if total_sec > 0.0:
		_cooldown_total = total_sec
	_refresh_visuals()


func set_selected(selected: bool) -> void:
	if _is_selected == selected:
		return
	_is_selected = selected
	_refresh_visuals()
	if is_inside_tree():
		var target_scale: Vector2 = Vector2(1.06, 1.06) if _is_selected else Vector2.ONE
		var tw: Tween = create_tween()
		tw.set_trans(Tween.TRANS_BACK)
		tw.set_ease(Tween.EASE_OUT)
		tw.tween_property(self, ^"scale", target_scale, 0.12)


func cancel_active_drag() -> void:
	if _drag_active:
		var ptr_idx: int = _active_pointer_index
		var last_pos: Vector2 = _last_viewport_pos
		_reset_pointer_state()
		_refresh_visuals()
		UiTheme.emit_bus4(self, &"seed_drag_ended", _plant_id, ptr_idx, last_pos, true)
	else:
		_reset_pointer_state()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION and _is_native_touch_suppressing_emulation():
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			accept_event()
			var had_gesture: bool = _press_active or _drag_active
			cancel_active_drag()
			if _is_selected:
				UiTheme.emit_bus0(self, &"seed_selection_cleared")
				UiTheme.emit_bus1(self, &"sfx_requested", "ui_cancel")
			elif had_gesture:
				UiTheme.emit_bus1(self, &"sfx_requested", "ui_cancel")
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		var ptr_index: int = 0 if mb.device == InputEvent.DEVICE_ID_EMULATION else -1
		if mb.pressed and not mb.canceled:
			_handle_pointer_press(false, ptr_index, mb.position)
		else:
			var vp_release: Vector2 = _local_to_viewport(mb.position)
			var ios_touches_cancelled: bool = mb.canceled or _is_ios_cancelled_position(vp_release, mb.position)
			_handle_pointer_release(false, ptr_index, mb.position, ios_touches_cancelled)
		return

	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION and _is_native_touch_suppressing_emulation():
			return
		if not _press_active or _is_touch_pointer:
			return
		_handle_pointer_move(false, _active_pointer_index, mm.position)
		return

	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.device == InputEvent.DEVICE_ID_EMULATION:
			return
		_last_native_touch_msec = Time.get_ticks_msec()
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
		_last_native_touch_msec = Time.get_ticks_msec()
		if not _press_active or not _is_touch_pointer or sd.index != _active_pointer_index:
			return
		_handle_pointer_move(true, sd.index, sd.position)


func _is_native_touch_suppressing_emulation() -> bool:
	if _is_touch_pointer and _press_active:
		return true
	var now_msec: int = Time.get_ticks_msec()
	return (now_msec - _last_native_touch_msec) >= 0 and (now_msec - _last_native_touch_msec) < 250


func _is_ios_cancelled_position(vp_pos: Vector2, local_pos: Vector2) -> bool:
	if not vp_pos.is_finite() or not local_pos.is_finite():
		return true
	if is_equal_approx(vp_pos.x, -1.0) and is_equal_approx(vp_pos.y, -1.0):
		return true
	return false


func _handle_pointer_press(is_touch: bool, pointer_index: int, local_pos: Vector2) -> void:
	accept_event()
	if _press_active:
		return
	if not can_activate() and not _is_selected:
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
			UiTheme.emit_bus3(self, &"seed_drag_started", _plant_id, pointer_index, vp_pos)
			UiTheme.emit_bus1(self, &"sfx_requested", "seed_pick")
			accept_event()
		return

	UiTheme.emit_bus3(self, &"seed_drag_moved", _plant_id, pointer_index, vp_pos)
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
		UiTheme.emit_bus4(self, &"seed_drag_ended", _plant_id, pointer_index, vp_pos, canceled)
		return

	if canceled:
		return

	# Recheck >= 10 px drag slop on release in case a fast swipe skipped motion events.
	if release_dist >= DRAG_SLOP_PX:
		if can_activate():
			UiTheme.emit_bus3(self, &"seed_drag_started", _plant_id, pointer_index, vp_pos)
			UiTheme.emit_bus4(self, &"seed_drag_ended", _plant_id, pointer_index, vp_pos, false)
		return

	if _is_selected:
		UiTheme.emit_bus0(self, &"seed_selection_cleared")
		UiTheme.emit_bus1(self, &"sfx_requested", "ui_cancel")
	elif can_activate():
		UiTheme.emit_bus1(self, &"seed_selected", _plant_id)
		UiTheme.emit_bus1(self, &"sfx_requested", "seed_pick")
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


func _play_reject_bump() -> void:
	if not is_inside_tree():
		return
	var tw: Tween = create_tween()
	tw.tween_property(self, ^"modulate", Color(1.0, 0.68, 0.68, 1.0), 0.06)
	tw.tween_property(self, ^"modulate", Color.WHITE, 0.14)


func _ensure_ui_built() -> void:
	if _nodes_built:
		return
	_nodes_built = true

	var border_col: Color = UiTheme.HYBRID_GOLD if _is_hybrid else UiTheme.GOLD_TRIM
	_style_normal = UiTheme.make_panel_style(UiTheme.PARCHMENT_CARD, border_col, 3, 12, 3, 4, 4)
	_style_selected = UiTheme.make_panel_style(Color(1.0, 0.99, 0.85, 1.0), Color(0.32, 0.94, 0.34, 1.0), 4, 12, 6, 4, 4)
	_style_disabled = UiTheme.make_panel_style(Color(0.76, 0.72, 0.62, 1.0), Color(0.45, 0.38, 0.28, 1.0), 2, 12, 1, 4, 4)
	_cost_pill_ready = UiTheme.make_panel_style(UiTheme.WOOD_DARK, UiTheme.GOLD_TRIM, 2, 7, 0, 4, 1)
	_cost_pill_poor = UiTheme.make_panel_style(Color(0.45, 0.11, 0.10, 0.96), Color(0.95, 0.40, 0.36, 1.0), 2, 7, 0, 4, 1)

	# Re-use scene-defined children if present in seed_packet.tscn, else build programmatically.
	_name_label = get_node_or_null("CardLayout/NameLabel") as Label
	_icon_rect = get_node_or_null("CardLayout/IconFrame/IconTexture") as TextureRect
	_cost_panel = get_node_or_null("CardLayout/CostPanel") as PanelContainer
	_cost_label = get_node_or_null("CardLayout/CostPanel/CostLabel") as Label
	_dim_overlay = get_node_or_null("OverlayLayer/DimOverlay") as ColorRect
	_cooldown_curtain = get_node_or_null("OverlayLayer/CooldownCurtain") as ColorRect
	_cooldown_label = get_node_or_null("OverlayLayer/CooldownLabel") as Label
	_selection_glow = get_node_or_null("OverlayLayer/SelectionGlow") as Panel

	if _name_label == null or _icon_rect == null or _cost_label == null:
		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.name = "CardLayout"
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_theme_constant_override(&"separation", 2)
		add_child(vbox)

		_name_label = Label.new()
		_name_label.name = "NameLabel"
		_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_name_label.clip_text = true
		_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		vbox.add_child(_name_label)

		var icon_frame: MarginContainer = MarginContainer.new()
		icon_frame.name = "IconFrame"
		icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
		icon_frame.add_theme_constant_override(&"margin_left", 6)
		icon_frame.add_theme_constant_override(&"margin_right", 6)
		icon_frame.add_theme_constant_override(&"margin_top", 2)
		icon_frame.add_theme_constant_override(&"margin_bottom", 2)
		vbox.add_child(icon_frame)

		_icon_rect = TextureRect.new()
		_icon_rect.name = "IconTexture"
		_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_icon_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_icon_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
		icon_frame.add_child(_icon_rect)

		_cost_panel = PanelContainer.new()
		_cost_panel.name = "CostPanel"
		_cost_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(_cost_panel)

		_cost_label = Label.new()
		_cost_label.name = "CostLabel"
		_cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_cost_panel.add_child(_cost_label)

	if _dim_overlay == null or _cooldown_curtain == null or _cooldown_label == null or _selection_glow == null:
		var overlay: Control = Control.new()
		overlay.name = "OverlayLayer"
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(overlay)

		_dim_overlay = ColorRect.new()
		_dim_overlay.name = "DimOverlay"
		_dim_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dim_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		_dim_overlay.color = Color(0.06, 0.05, 0.04, 0.45)
		_dim_overlay.visible = false
		overlay.add_child(_dim_overlay)

		_cooldown_curtain = ColorRect.new()
		_cooldown_curtain.name = "CooldownCurtain"
		_cooldown_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cooldown_curtain.anchor_left = 0.0
		_cooldown_curtain.anchor_top = 0.0
		_cooldown_curtain.anchor_right = 1.0
		_cooldown_curtain.anchor_bottom = 0.0
		_cooldown_curtain.offset_left = 0.0
		_cooldown_curtain.offset_top = 0.0
		_cooldown_curtain.offset_right = 0.0
		_cooldown_curtain.offset_bottom = 0.0
		_cooldown_curtain.color = Color(0.04, 0.06, 0.09, 0.72)
		_cooldown_curtain.visible = false
		overlay.add_child(_cooldown_curtain)

		_cooldown_label = Label.new()
		_cooldown_label.name = "CooldownLabel"
		_cooldown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cooldown_label.set_anchors_preset(Control.PRESET_FULL_RECT)
		_cooldown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_cooldown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_cooldown_label.visible = false
		overlay.add_child(_cooldown_label)

		_selection_glow = Panel.new()
		_selection_glow.name = "SelectionGlow"
		_selection_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_selection_glow.set_anchors_preset(Control.PRESET_FULL_RECT)
		_selection_glow.visible = false
		overlay.add_child(_selection_glow)

	if _cooldown_curtain != null:
		var hairline: ColorRect = _cooldown_curtain.get_node_or_null("CooldownEdge") as ColorRect
		if hairline == null:
			hairline = ColorRect.new()
			hairline.name = "CooldownEdge"
			hairline.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hairline.anchor_left = 0.0
			hairline.anchor_top = 1.0
			hairline.anchor_right = 1.0
			hairline.anchor_bottom = 1.0
			hairline.offset_top = -2.0
			hairline.offset_bottom = 0.0
			hairline.color = Color(0.82, 0.96, 1.0, 0.92)
			_cooldown_curtain.add_child(hairline)

	if _selection_glow != null:
		var glow_style: StyleBoxFlat = UiTheme.make_panel_style(Color(0.55, 1.0, 0.35, 0.14), Color(1.0, 0.94, 0.35, 1.0), 4, 10, 0, 0, 0)
		_selection_glow.add_theme_stylebox_override(&"panel", glow_style)

	UiTheme.style_label(_name_label, 14, UiTheme.INK_DARK, 0)
	UiTheme.style_label(_cost_label, 20, UiTheme.GOLD_BRIGHT, 2)
	UiTheme.style_label(_cooldown_label, 22, Color.WHITE, 3)


func _apply_plant_content() -> void:
	if _name_label != null:
		_name_label.text = _display_name
	if _cost_label != null:
		_cost_label.text = str(_sun_cost)
	if _icon_rect != null and not _plant_id.is_empty():
		_icon_rect.texture = UiTheme.get_plant_icon(_plant_id, 96)
	tooltip_text = "%s (%d Sun)" % [_display_name, _sun_cost]


func _refresh_visuals() -> void:
	if not _nodes_built:
		return

	var affordable: bool = is_affordable()
	var cooling: bool = is_on_cooldown()
	var ready_now: bool = affordable and not cooling

	if _is_selected or _drag_active:
		add_theme_stylebox_override(&"panel", _style_selected)
	elif ready_now:
		add_theme_stylebox_override(&"panel", _style_normal)
	else:
		add_theme_stylebox_override(&"panel", _style_disabled)

	if _cost_panel != null:
		_cost_panel.add_theme_stylebox_override(&"panel", _cost_pill_ready if affordable else _cost_pill_poor)
	if _cost_label != null:
		_cost_label.add_theme_color_override(&"font_color", UiTheme.GOLD_BRIGHT if affordable else Color(1.0, 0.65, 0.60, 1.0))

	if _dim_overlay != null:
		_dim_overlay.visible = not affordable and not cooling

	var ratio: float = get_cooldown_ratio()
	if _cooldown_curtain != null:
		_cooldown_curtain.visible = cooling
		_cooldown_curtain.anchor_top = 0.0
		_cooldown_curtain.anchor_bottom = ratio
		_cooldown_curtain.offset_top = 0.0
		_cooldown_curtain.offset_bottom = 0.0

	if _cooldown_label != null:
		_cooldown_label.visible = cooling
		if cooling:
			_cooldown_label.text = "%.1fs" % _cooldown_remaining

	if _selection_glow != null:
		_selection_glow.visible = _is_selected or _drag_active
