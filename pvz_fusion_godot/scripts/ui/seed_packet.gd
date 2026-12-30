class_name SeedPacket
extends PanelContainer

## Authentic PvZ2 horizontal left-rail Seed Packet card (180x136 >= 122x132 logical px HIG target).
## Features glossy teal/parchment bezel, large painted plant portrait, bold bottom-right sun pill,
## vertical recharge curtain + countdown timer, and dual Tap (< 10 px slop) + Continuous Drag (>= 10 px)
## via EventBus.seed_drag_started / seed_drag_moved / seed_drag_ended on both iOS touch and Windows mouse.

const MIN_CARD_SIZE: Vector2 = Vector2(180.0, 132.0)
const DRAG_SLOP_PX: float = 10.0

var _plant_id: String = ""
var _display_name: String = ""
var _sun_cost: int = 0
var _current_sun: int = 0
var _cooldown_remaining: float = 0.0
var _cooldown_total: float = 0.0
var _was_on_cooldown: bool = false
var _is_selected: bool = false
var _is_hybrid: bool = false
var _input_blocked: bool = false

# Active pointer tracking for tap vs continuous drag
var _press_active: bool = false
var _drag_active: bool = false
var _scroll_locked: bool = false
var _is_touch_pointer: bool = false
var _active_pointer_index: int = -1
var _press_local_pos: Vector2 = Vector2.ZERO
var _press_vp_pos: Vector2 = Vector2.ZERO
var _scroll_last_vp_y: float = 0.0
var _last_viewport_pos: Vector2 = Vector2.ZERO

# Cached PvZ2 painted textures & fallback styles
var _tex_card_normal: Texture2D = null
var _tex_card_selected: Texture2D = null
var _style_empty: StyleBoxEmpty = null
var _style_normal: StyleBoxFlat = null
var _style_selected: StyleBoxFlat = null
var _style_disabled: StyleBoxFlat = null

# Internal visual nodes
var _card_root: Control = null
var _card_bg: TextureRect = null
var _name_label: Label = null
var _icon_rect: TextureRect = null
var _cost_label: Label = null
var _dim_overlay: ColorRect = null
var _cooldown_curtain: ColorRect = null
var _cooldown_label: Label = null
var _ready_flash: ColorRect = null
var _selection_glow: Panel = null
var _select_tween: Tween = null
var _ready_tween: Tween = null
var _nodes_built: bool = false


func _ready() -> void:
	custom_minimum_size = MIN_CARD_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	pivot_offset = MIN_CARD_SIZE * 0.5
	_ensure_ui_built()
	_refresh_visuals()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_EXIT_TREE:
			cancel_active_drag()
		NOTIFICATION_VISIBILITY_CHANGED:
			if not is_visible_in_tree():
				cancel_active_drag()


func set_input_blocked(blocked: bool) -> void:
	_input_blocked = blocked
	if blocked:
		cancel_active_drag()
		set_selected(false)


func set_card_height(height_px: float) -> void:
	var clamped_h: float = clampf(height_px, 122.0, 136.0)
	custom_minimum_size = Vector2(MIN_CARD_SIZE.x, clamped_h)
	pivot_offset = custom_minimum_size * 0.5


func is_press_active() -> bool:
	return _press_active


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
	_was_on_cooldown = false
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
	return not _plant_id.is_empty() and is_affordable() and not is_on_cooldown() and not _input_blocked and not _is_paused()


func update_sun(current_sun: int) -> void:
	_current_sun = current_sun
	_refresh_visuals()


func update_cooldown(remaining_sec: float, total_sec: float) -> void:
	var prev_cooling: bool = _was_on_cooldown
	_cooldown_remaining = maxf(0.0, remaining_sec)
	if total_sec > 0.0:
		_cooldown_total = total_sec
	var now_cooling: bool = is_on_cooldown()
	_was_on_cooldown = now_cooling
	_refresh_visuals()
	if prev_cooling and not now_cooling:
		_play_ready_flash()


func set_selected(selected: bool) -> void:
	if _is_selected == selected:
		return
	_is_selected = selected
	_refresh_visuals()
	if is_inside_tree():
		if _select_tween != null and _select_tween.is_valid():
			_select_tween.kill()
		var target_scale: Vector2 = Vector2(1.06, 1.06) if _is_selected else Vector2.ONE
		var target_x: float = 8.0 if _is_selected else 0.0
		_select_tween = create_tween()
		_select_tween.set_trans(Tween.TRANS_BACK)
		_select_tween.set_ease(Tween.EASE_OUT)
		_select_tween.tween_property(self, ^"scale", target_scale, 0.13)
		if _card_root != null:
			_select_tween.parallel().tween_property(_card_root, ^"position:x", target_x, 0.13)


func cancel_active_drag() -> void:
	if _drag_active:
		var ptr_idx: int = _active_pointer_index
		var last_pos: Vector2 = _last_viewport_pos
		_reset_pointer_state()
		_refresh_visuals()
		UiTheme.emit_bus4(self, &"seed_drag_ended", _plant_id, ptr_idx, last_pos, true)
	else:
		_reset_pointer_state()


func _input(event: InputEvent) -> void:
	# Handle native touch directly so iOS never relies on DEVICE_ID_EMULATION mouse synthesis
	if not is_visible_in_tree() or _is_paused() or _input_blocked:
		return
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var local_pos: Vector2 = _viewport_to_local(st.position)
		if st.pressed and not st.canceled:
			if not _press_active and _is_local_point_inside(local_pos) and _is_viewport_point_in_ancestor_clip(st.position):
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
				UiTheme.emit_bus0(self, &"seed_selection_cleared")
				UiTheme.emit_bus1(self, &"sfx_requested", "ui_cancel")
			elif had_gesture:
				UiTheme.emit_bus1(self, &"sfx_requested", "ui_cancel")
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed and not mb.canceled:
			_handle_pointer_press(false, -1, mb.position)
		else:
			var vp_release: Vector2 = _local_to_viewport(mb.position)
			var ios_touches_cancelled: bool = mb.canceled or _is_ios_cancelled_position(vp_release, mb.position)
			_handle_pointer_release(false, -1, mb.position, ios_touches_cancelled)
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


func _is_paused() -> bool:
	if not is_inside_tree():
		return false
	var tree: SceneTree = get_tree()
	return tree != null and tree.paused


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


func _is_viewport_point_in_ancestor_clip(vp_pos: Vector2) -> bool:
	if not vp_pos.is_finite():
		return false
	var ancestor: Node = get_parent()
	while ancestor != null:
		if ancestor is Control:
			var ctrl: Control = ancestor as Control
			if ctrl is ScrollContainer or ctrl.clip_contents:
				var xform: Transform2D = ctrl.get_global_transform_with_canvas()
				if not is_zero_approx(xform.determinant()):
					var lp: Vector2 = xform.affine_inverse() * vp_pos
					if not Rect2(Vector2.ZERO, ctrl.size).has_point(lp):
						return false
		ancestor = ancestor.get_parent()
	return true


func _find_overflowing_scroll_container() -> ScrollContainer:
	var ancestor: Node = get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			var sc: ScrollContainer = ancestor as ScrollContainer
			var vbar: VScrollBar = sc.get_v_scroll_bar()
			if vbar != null and vbar.max_value > vbar.page + 1.0:
				return sc
			return null
		ancestor = ancestor.get_parent()
	return null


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
	_scroll_locked = false
	_is_touch_pointer = is_touch
	_active_pointer_index = pointer_index
	_press_local_pos = local_pos
	_press_vp_pos = _local_to_viewport(local_pos)
	_scroll_last_vp_y = _press_vp_pos.y
	_last_viewport_pos = _press_vp_pos


func _handle_pointer_move(is_touch: bool, pointer_index: int, local_pos: Vector2) -> void:
	if not _press_active or _is_touch_pointer != is_touch or _active_pointer_index != pointer_index:
		return
	var vp_pos: Vector2 = _local_to_viewport(local_pos)
	_last_viewport_pos = vp_pos

	if _scroll_locked:
		var sc_active: ScrollContainer = _find_overflowing_scroll_container()
		if sc_active != null:
			var delta_y: float = _scroll_last_vp_y - vp_pos.y
			sc_active.scroll_vertical = maxi(0, sc_active.scroll_vertical + int(roundf(delta_y)))
		_scroll_last_vp_y = vp_pos.y
		accept_event()
		return

	if not _drag_active:
		var delta_vp: Vector2 = vp_pos - _press_vp_pos
		if local_pos.distance_to(_press_local_pos) >= DRAG_SLOP_PX:
			if is_touch and absf(delta_vp.y) > absf(delta_vp.x) * 1.25:
				var sc: ScrollContainer = _find_overflowing_scroll_container()
				if sc != null:
					_scroll_locked = true
					_scroll_last_vp_y = vp_pos.y
					sc.scroll_vertical = maxi(0, sc.scroll_vertical - int(roundf(delta_vp.y)))
					accept_event()
					return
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
	var was_scrolling: bool = _scroll_locked
	var release_dist: float = local_pos.distance_to(_press_local_pos) if local_pos.is_finite() else 0.0
	_reset_pointer_state()
	_refresh_visuals()

	if was_scrolling:
		return

	if was_dragging:
		UiTheme.emit_bus4(self, &"seed_drag_ended", _plant_id, pointer_index, vp_pos, canceled)
		return

	if canceled:
		return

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
	_scroll_locked = false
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


func _play_ready_flash() -> void:
	if not is_inside_tree() or _ready_flash == null:
		return
	if _ready_tween != null and _ready_tween.is_valid():
		_ready_tween.kill()
	_ready_flash.visible = true
	_ready_flash.color = Color(1.0, 0.98, 0.78, 0.78)
	_ready_tween = create_tween()
	_ready_tween.tween_property(_ready_flash, ^"color:a", 0.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if _card_root != null:
		_card_root.pivot_offset = MIN_CARD_SIZE * 0.5
		_ready_tween.parallel().tween_property(_card_root, ^"scale", Vector2(1.06, 1.06), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_ready_tween.tween_property(_card_root, ^"scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_ready_tween.tween_callback(func() -> void:
		if is_instance_valid(_ready_flash):
			_ready_flash.visible = false
	)


func _ensure_ui_built() -> void:
	if _nodes_built:
		return
	_nodes_built = true

	_tex_card_normal = UiTheme.load_ui_texture("hud_seed_packet")
	_tex_card_selected = UiTheme.load_ui_texture("hud_seed_packet_selected")
	_style_empty = UiTheme.make_empty_stylebox(0, 0)

	# Crisp fallback styles when running without painted UI art
	var border_col: Color = UiTheme.HYBRID_GOLD if _is_hybrid else Color(0.18, 0.56, 0.44, 1.0)
	_style_normal = UiTheme.make_panel_style(Color(0.95, 0.96, 0.88, 1.0), border_col, 4, 14, 4, 5, 4)
	_style_selected = UiTheme.make_panel_style(Color(0.98, 1.0, 0.84, 1.0), Color(0.36, 0.98, 0.36, 1.0), 4, 14, 7, 5, 4)
	_style_disabled = UiTheme.make_panel_style(Color(0.72, 0.74, 0.68, 1.0), Color(0.28, 0.38, 0.34, 1.0), 3, 14, 1, 5, 4)

	if _tex_card_normal != null:
		add_theme_stylebox_override(&"panel", _style_empty)

	_card_root = Control.new()
	_card_root.name = "CardRoot"
	_card_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_card_root)

	if _tex_card_normal != null:
		_card_bg = TextureRect.new()
		_card_bg.name = "CardFrame"
		_card_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		_card_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_card_bg.stretch_mode = TextureRect.STRETCH_SCALE
		_card_bg.texture = _tex_card_normal
		_card_root.add_child(_card_bg)

	# Large, vibrant painted plant portrait dominating the sunlit sky-and-grass window (authentic PvZ2!)
	_icon_rect = TextureRect.new()
	_icon_rect.name = "IconTexture"
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_rect.anchor_left = 0.06
	_icon_rect.anchor_top = 0.05
	_icon_rect.anchor_right = 0.80
	_icon_rect.anchor_bottom = 0.91
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_card_root.add_child(_icon_rect)

	# Hidden metadata label (real PvZ2 seed packets showcase the big plant art & sun cost with zero name clutter)
	_name_label = Label.new()
	_name_label.name = "NameLabel"
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.visible = false
	_card_root.add_child(_name_label)

	# Sun cost sits cleanly inside the sculpted bottom-right curved cream-gold tab!
	_cost_label = Label.new()
	_cost_label.name = "CostLabel"
	_cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cost_label.anchor_left = 0.67
	_cost_label.anchor_top = 0.65
	_cost_label.anchor_right = 0.96
	_cost_label.anchor_bottom = 0.95
	_cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cost_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_card_root.add_child(_cost_label)

	var overlay: Control = Control.new()
	overlay.name = "OverlayLayer"
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.offset_left = 7.0
	overlay.offset_top = 6.0
	overlay.offset_right = -7.0
	overlay.offset_bottom = -6.0
	_card_root.add_child(overlay)

	_dim_overlay = ColorRect.new()
	_dim_overlay.name = "DimOverlay"
	_dim_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim_overlay.color = Color(0.05, 0.08, 0.12, 0.44)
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
	_cooldown_curtain.color = Color(0.04, 0.09, 0.12, 0.68)
	_cooldown_curtain.visible = false
	overlay.add_child(_cooldown_curtain)

	var hairline: ColorRect = ColorRect.new()
	hairline.name = "CooldownEdge"
	hairline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hairline.anchor_left = 0.0
	hairline.anchor_top = 1.0
	hairline.anchor_right = 1.0
	hairline.anchor_bottom = 1.0
	hairline.offset_top = -2.0
	hairline.offset_bottom = 0.0
	hairline.color = Color(0.76, 0.98, 1.0, 0.94)
	_cooldown_curtain.add_child(hairline)

	_cooldown_label = Label.new()
	_cooldown_label.name = "CooldownLabel"
	_cooldown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cooldown_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cooldown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cooldown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cooldown_label.visible = false
	overlay.add_child(_cooldown_label)

	_ready_flash = ColorRect.new()
	_ready_flash.name = "ReadyFlash"
	_ready_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ready_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ready_flash.color = Color(1.0, 0.98, 0.78, 0.0)
	_ready_flash.visible = false
	overlay.add_child(_ready_flash)

	_selection_glow = Panel.new()
	_selection_glow.name = "SelectionGlow"
	_selection_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_selection_glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	_selection_glow.offset_left = -3.0
	_selection_glow.offset_top = -3.0
	_selection_glow.offset_right = 3.0
	_selection_glow.offset_bottom = 3.0
	_selection_glow.visible = false
	var glow_style: StyleBoxFlat = UiTheme.make_panel_style(Color(1.0, 0.95, 0.35, 0.12), Color(1.0, 0.96, 0.38, 1.0), 4, 14, 0, 0, 0)
	_selection_glow.add_theme_stylebox_override(&"panel", glow_style)
	overlay.add_child(_selection_glow)

	UiTheme.style_label(_cost_label, 22, UiTheme.INK_DARK, 0)
	UiTheme.style_label(_cooldown_label, 25, Color.WHITE, 4)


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

	if _card_bg != null and _tex_card_normal != null:
		add_theme_stylebox_override(&"panel", _style_empty)
		var use_gold_frame: bool = (_is_selected or _drag_active or _is_hybrid) and _tex_card_selected != null
		_card_bg.texture = _tex_card_selected if use_gold_frame else _tex_card_normal
		if _is_selected or _drag_active:
			_card_bg.modulate = Color(1.08, 1.08, 1.04, 1.0)
			if _icon_rect != null:
				_icon_rect.modulate = Color(1.06, 1.06, 1.04, 1.0)
		elif ready_now:
			_card_bg.modulate = Color.WHITE
			if _icon_rect != null:
				_icon_rect.modulate = Color.WHITE
		else:
			_card_bg.modulate = Color(0.76, 0.78, 0.80, 1.0)
			if _icon_rect != null:
				_icon_rect.modulate = Color(0.74, 0.76, 0.78, 1.0)
	else:
		if _is_selected or _drag_active:
			add_theme_stylebox_override(&"panel", _style_selected)
		elif ready_now:
			add_theme_stylebox_override(&"panel", _style_normal)
		else:
			add_theme_stylebox_override(&"panel", _style_disabled)

	if _cost_label != null:
		if affordable:
			UiTheme.style_label(_cost_label, 23, UiTheme.INK_DARK, 0)
		else:
			UiTheme.style_label(_cost_label, 23, Color(0.78, 0.11, 0.09, 1.0), 0)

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
