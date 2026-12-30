extends SceneTree

## Headless verification suite for Phase 3 & 4 PvZ2 UI, SafeAreaContainer,
## SeedPacket (tap + continuous drag), HudController, FusionAlmanacController,
## and LevelSelectController.

const HUD_SCENE: PackedScene = preload("res://scenes/ui/hud.tscn")
const ALMANAC_SCENE: PackedScene = preload("res://scenes/ui/fusion_almanac.tscn")
const LEVEL_SELECT_SCENE: PackedScene = preload("res://scenes/ui/level_select_overlay.tscn")

var _failures: Array[String] = []
var _checks: int = 0

var _selected_seeds: Array[String] = []
var _selection_cleared_count: int = 0
var _drag_starts: Array[Dictionary] = []
var _drag_moves: Array[Dictionary] = []
var _drag_ends: Array[Dictionary] = []
var _shovel_events: Array[bool] = []
var _speed_events: Array[float] = []
var _almanac_open_events: Array[String] = []
var _almanac_closed_count: int = 0
var _level_start_events: Array[int] = []
var _level_select_req_count: int = 0
var _pause_events: Array[bool] = []
var _sun_hud_targets: Array[Vector2] = []
var _pf_hud_targets: Array[Vector2] = []
var _pf_selected_events: Array[bool] = []
var _pf_drag_starts: Array[Dictionary] = []
var _pf_drag_moves: Array[Dictionary] = []
var _pf_drag_ends: Array[Dictionary] = []
var _mute_events: Array[bool] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bus: Node = root.get_node_or_null("EventBus")
	var registry: Node = root.get_node_or_null("FusionRegistry")
	_expect(bus != null, "EventBus autoload must exist")
	_expect(registry != null, "FusionRegistry autoload must exist")
	if bus == null or registry == null:
		_finish()
		return

	_connect_test_listeners(bus)
	_test_safe_area_math()
	_test_hud_and_seed_packets(bus, registry)
	_test_fusion_almanac(registry)
	_test_level_select(registry)
	_test_overlay_cancel_priority()
	_disconnect_test_listeners(bus)

	# Restore global engine & registry state cleanly
	Engine.time_scale = 1.0
	paused = false
	registry.call(&"reset_almanac_state")
	await process_frame
	await process_frame
	_finish()


func _test_safe_area_math() -> void:
	# 1. Realistic iPhone 15 Pro landscape (2556x1179 display, canvas_items expand -> 2341.0 x 1080.0 viewport)
	var scale_factor: float = 1179.0 / 1080.0
	var screen_xform: Transform2D = Transform2D(Vector2(scale_factor, 0.0), Vector2(0.0, scale_factor), Vector2.ZERO)
	var parent_size: Vector2 = Vector2(2341.0, 1080.0)
	var safe_px: Rect2i = Rect2i(177, 0, 2202, 1116)
	var offsets: Vector4 = SafeAreaContainer.compute_safe_offsets(parent_size, screen_xform, safe_px)
	var expected_left: float = ceilf(177.0 / scale_factor)
	var expected_right: float = floorf(2379.0 / scale_factor) - 2341.0
	var expected_bottom: float = floorf(1116.0 / scale_factor) - 1080.0
	_expect(is_equal_approx(offsets.x, expected_left), "SafeArea left inset mismatch: got %s expected %s" % [str(offsets.x), str(expected_left)])
	_expect(is_equal_approx(offsets.y, 0.0), "SafeArea top inset should be 0.0, got %s" % str(offsets.y))
	_expect(is_equal_approx(offsets.z, expected_right), "SafeArea right inset mismatch: got %s expected %s" % [str(offsets.z), str(expected_right)])
	_expect(is_equal_approx(offsets.w, expected_bottom), "SafeArea bottom inset mismatch: got %s expected %s" % [str(offsets.w), str(expected_bottom)])
	_expect(offsets.x > 0.0 and offsets.z < 0.0 and offsets.w < 0.0, "SafeArea offsets must inset inward")

	# 2. Empty headless safe area -> zero offsets
	_expect(SafeAreaContainer.compute_safe_offsets(Vector2(1920.0, 1080.0), Transform2D.IDENTITY, Rect2i(0, 0, 0, 0)) == Vector4.ZERO, "Empty safe area must yield zero offsets")

	# 3. Singular transform -> zero offsets
	_expect(SafeAreaContainer.compute_safe_offsets(Vector2(1920.0, 1080.0), Transform2D(Vector2.ZERO, Vector2.ZERO, Vector2.ZERO), safe_px) == Vector4.ZERO, "Singular transform must yield zero offsets")

	# 4. SafeAreaContainer mouse_filter must be MOUSE_FILTER_IGNORE + stretched transform & reentrant resize guard
	var bounds: Control = Control.new()
	bounds.size = Vector2(1920.0, 1080.0)
	bounds.position = Vector2(40.0, 20.0)
	var safe_node: SafeAreaContainer = SafeAreaContainer.new()
	bounds.add_child(safe_node)
	root.add_child(bounds)
	_expect(safe_node.mouse_filter == Control.MOUSE_FILTER_IGNORE, "SafeAreaContainer must use MOUSE_FILTER_IGNORE")
	var composed_xform: Transform2D = SafeAreaContainer.resolve_parent_screen_transform(bounds, root)
	var expected_xform: Transform2D = root.get_screen_transform() * bounds.get_global_transform_with_canvas()
	_expect(composed_xform.is_equal_approx(expected_xform), "SafeAreaContainer must compose viewport screen transform with parent canvas transform")
	safe_node.notification(Control.NOTIFICATION_RESIZED)
	root.remove_child(bounds)
	bounds.free()


func _test_hud_and_seed_packets(bus: Node, registry: Node) -> void:
	var hud_node: Node = HUD_SCENE.instantiate()
	var hud: HudController = hud_node as HudController
	_expect(hud != null, "hud.tscn root must be HudController")
	if hud == null:
		hud_node.free()
		return
	root.add_child(hud)

	# Passive full-screen container MOUSE_FILTER_IGNORE audit
	_expect(hud.mouse_filter == Control.MOUSE_FILTER_IGNORE, "HUD root must use MOUSE_FILTER_IGNORE")
	var safe_root: Control = hud.get_node_or_null("SafeAreaRoot") as Control
	var banner_overlay: Control = hud.get_node_or_null("BannerOverlay") as Control
	_expect(safe_root != null and safe_root.mouse_filter == Control.MOUSE_FILTER_IGNORE, "HUD SafeAreaRoot must use MOUSE_FILTER_IGNORE")
	_expect(banner_overlay != null and banner_overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE, "HUD BannerOverlay must use MOUSE_FILTER_IGNORE")

	var level1: LevelData = registry.call(&"get_level", 1) as LevelData
	_expect(level1 != null, "Level 1 must exist in FusionRegistry")
	_sun_hud_targets.clear()
	_pf_hud_targets.clear()
	hud.setup_for_level(level1, 500)
	_expect(hud.get_current_sun() == 500, "HUD initial sun must be 500")
	_expect(hud.get_flag_marker_count() == 1, "Level 1 must create 1 Flag marker (W10)")
	_expect(hud.get_left_rail_max_x() <= 214.0, "All left-rail PvZ2 HUD panels must stay strictly <= X=214 (got %.1f)" % hud.get_left_rail_max_x())
	_expect(hud.get_wave_panel_left_offset() >= -280.0, "WaveProgressPanel must sit strictly right of Col 8 (offset_left >= -280, got %.1f)" % hud.get_wave_panel_left_offset())
	_expect(hud.get_utility_button_min_height() >= 122.0, "All top-right HUD utility buttons must meet >=122px HIG touch height (got %.1f)" % hud.get_utility_button_min_height())
	_expect(not _sun_hud_targets.is_empty() and _sun_hud_targets[-1].is_finite(), "HUD must emit sun_hud_target_updated on setup_for_level")
	_expect(not _pf_hud_targets.is_empty() and _pf_hud_targets[-1].is_finite(), "HUD must emit plant_food_hud_target_updated on setup_for_level")

	var seed_col: VBoxContainer = hud.get_node_or_null("SafeAreaRoot/SeedRailPanel/SeedScroll/SeedColumn") as VBoxContainer
	_expect(seed_col != null, "SeedRailPanel must stack horizontal PvZ2 SeedPackets vertically in SeedScroll/SeedColumn")

	var packets: Array[SeedPacket] = hud.get_seed_packets()
	_expect(packets.size() >= 5, "HUD must create at least 5 base seed packets")
	for pkt: SeedPacket in packets:
		_expect(pkt.custom_minimum_size.x >= 122.0 and pkt.custom_minimum_size.y >= 132.0, "SeedPacket %s must meet >= 122x132 touch target" % pkt.get_plant_id())
		_expect(pkt.mouse_filter == Control.MOUSE_FILTER_STOP, "SeedPacket %s must capture input with MOUSE_FILTER_STOP" % pkt.get_plant_id())

	# Wave C: Verify 6-card Level 1-8 safe-area Seed Rail at both 1080p and notched 920p (zero overlap with Plant Food, >= 122px HIG!)
	var level8: LevelData = registry.call(&"get_level", 8) as LevelData
	_expect(level8 != null, "Level 8 must exist in FusionRegistry")
	if level8 != null:
		hud.setup_for_level(level8, 500)
		var packets_lv8: Array[SeedPacket] = hud.get_seed_packets()
		_expect(packets_lv8.size() == 6, "Level 8 HUD must create all 6 base seed packets including Chomper (got %d)" % packets_lv8.size())
		_expect(hud.get_seed_packet("chomper") != null, "Level 8 HUD must include Chomper seed packet")
		var rail_1080: Rect2 = hud.get_seed_rail_rect_in_safe_area()
		var pf_1080: Rect2 = hud.get_plant_food_rect_in_safe_area()
		_expect(rail_1080.end.y <= pf_1080.position.y, "6-card SeedRailPanel must end strictly above PlantFoodTray at 1080p (rail_end=%.1f pf_top=%.1f)" % [rail_1080.end.y, pf_1080.position.y])
		for pkt6: SeedPacket in packets_lv8:
			_expect(pkt6.custom_minimum_size.y >= 122.0, "Level 8 SeedPacket %s must preserve >= 122px HIG height at 1080p" % pkt6.get_plant_id())
		# Simulate notched iPhone landscape safe area height (920px) without overriding anchored Control size
		hud._reflow_seed_rail(920.0)
		var rail_920: Rect2 = hud.get_seed_rail_rect_in_safe_area(920.0)
		var pf_920: Rect2 = hud.get_plant_food_rect_in_safe_area(920.0)
		_expect(rail_920.end.y <= pf_920.position.y, "6-card SeedRailPanel must stay above PlantFoodTray at notched 920p (rail_end=%.1f pf_top=%.1f)" % [rail_920.end.y, pf_920.position.y])
		for pkt6_n: SeedPacket in packets_lv8:
			_expect(pkt6_n.custom_minimum_size.y >= 122.0, "Level 8 SeedPacket %s must never shrink below 122px Apple HIG floor on notched iPhones" % pkt6_n.get_plant_id())
		# Restore Level 1 & 1080p for subsequent tap/drag assertions
		hud.setup_for_level(level1, 500)

	var pea_pkt: SeedPacket = hud.get_seed_packet("peashooter")
	_expect(pea_pkt != null, "Peashooter seed packet must exist")
	if pea_pkt != null:
		# Tap (< 10 px slop) selects then deselects
		_selected_seeds.clear()
		_selection_cleared_count = 0
		pea_pkt._gui_input(_make_mouse_btn(Vector2(40.0, 40.0), true))
		pea_pkt._gui_input(_make_mouse_btn(Vector2(44.0, 43.0), false))
		_expect(_selected_seeds == ["peashooter"], "Tap on peashooter must emit seed_selected('peashooter')")
		_expect(pea_pkt.is_selected(), "Peashooter packet must reflect selected state")

		pea_pkt._gui_input(_make_mouse_btn(Vector2(40.0, 40.0), true))
		pea_pkt._gui_input(_make_mouse_btn(Vector2(41.0, 41.0), false))
		_expect(_selection_cleared_count == 1, "Second tap on selected packet must emit seed_selection_cleared")
		_expect(not pea_pkt.is_selected(), "Peashooter packet must clear selected state")

		# Continuous Mouse Drag (>= 10 px slop) suppresses tap and emits drag lifecycle
		_selected_seeds.clear()
		_drag_starts.clear()
		_drag_moves.clear()
		_drag_ends.clear()
		pea_pkt._gui_input(_make_mouse_btn(Vector2(50.0, 50.0), true))
		pea_pkt._gui_input(_make_mouse_motion(Vector2(50.0, 85.0)))
		pea_pkt._gui_input(_make_mouse_motion(Vector2(180.0, 260.0)))
		pea_pkt._gui_input(_make_mouse_btn(Vector2(180.0, 260.0), false))
		_expect(_selected_seeds.is_empty(), "Drag must suppress normal tap seed_selected")
		_expect(_drag_starts.size() == 1 and str(_drag_starts[0].get("plant_id", "")) == "peashooter", "Mouse drag must emit seed_drag_started")
		_expect(_drag_moves.size() == 1, "Continued mouse drag must emit seed_drag_moved")
		var end_cancel_raw: Variant = _drag_ends[0].get("cancelled", true) if not _drag_ends.is_empty() else true
		var end_cancel: bool = (end_cancel_raw as bool) if (end_cancel_raw is bool) else true
		_expect(_drag_ends.size() == 1 and not end_cancel, "Mouse release must emit seed_drag_ended(cancelled=false)")

		# Touch Drag + Cancel
		_drag_starts.clear()
		_drag_moves.clear()
		_drag_ends.clear()
		pea_pkt._gui_input(_make_touch(3, Vector2(40.0, 40.0), true))
		pea_pkt._gui_input(_make_touch_drag(3, Vector2(40.0, 72.0)))
		pea_pkt._gui_input(_make_touch_drag(3, Vector2(120.0, 200.0)))
		var cancel_ev: InputEventScreenTouch = _make_touch(3, Vector2(120.0, 200.0), false)
		cancel_ev.canceled = true
		pea_pkt._gui_input(cancel_ev)
		var ptr_raw: Variant = _drag_starts[0].get("pointer_index", -99) if not _drag_starts.is_empty() else -99
		var ptr_val: int = (ptr_raw as int) if (ptr_raw is int) else -99
		_expect(_drag_starts.size() == 1 and ptr_val == 3, "Touch drag must preserve finger index")
		_expect(_drag_moves.size() == 1, "Touch drag motion must emit seed_drag_moved")
		var touch_cancel_raw: Variant = _drag_ends[0].get("cancelled", false) if not _drag_ends.is_empty() else false
		var touch_cancel: bool = (touch_cancel_raw as bool) if (touch_cancel_raw is bool) else false
		_expect(_drag_ends.size() == 1 and touch_cancel, "Canceled touch must emit seed_drag_ended(cancelled=true)")

		# B1 regression: emulated mouse press BEFORE native touch must NEVER lock _press_active
		_selected_seeds.clear()
		var emu_press: InputEventMouseButton = _make_mouse_btn(Vector2(40.0, 40.0), true)
		emu_press.device = InputEvent.DEVICE_ID_EMULATION
		var emu_rel: InputEventMouseButton = _make_mouse_btn(Vector2(40.0, 40.0), false)
		emu_rel.device = InputEvent.DEVICE_ID_EMULATION
		pea_pkt._gui_input(emu_press)
		_expect(not pea_pkt.is_press_active(), "B1 regression: DEVICE_ID_EMULATION mouse press must be ignored on SeedPacket")
		pea_pkt._gui_input(_make_touch(0, Vector2(40.0, 40.0), true))
		pea_pkt._gui_input(emu_rel)
		pea_pkt._gui_input(_make_touch(0, Vector2(40.0, 40.0), false))
		_expect(not pea_pkt.is_press_active(), "B1 regression: SeedPacket _press_active must not stay locked after iOS short tap")
		_expect(_selected_seeds == ["peashooter"], "B1 regression: native touch tap must succeed cleanly after ignored emulated mouse press")
		bus.emit_signal(&"seed_selection_cleared")

		# Fast single-frame swipe (>= 10 px between press and release without motion event) must not trigger tap
		_selected_seeds.clear()
		_drag_starts.clear()
		_drag_ends.clear()
		pea_pkt._gui_input(_make_mouse_btn(Vector2(20.0, 20.0), true))
		pea_pkt._gui_input(_make_mouse_btn(Vector2(20.0, 60.0), false))
		_expect(_selected_seeds.is_empty(), "Fast >=10px swipe release must suppress tap selection")
		_expect(_drag_starts.size() == 1 and _drag_ends.size() == 1, "Fast >=10px swipe release must emit drag start+end")

		# iOS touchesCancelled (-1, -1 viewport release) cancels gesture without tap or plant
		_selected_seeds.clear()
		_drag_ends.clear()
		pea_pkt._gui_input(_make_mouse_btn(Vector2(40.0, 40.0), true))
		var inv_local_neg1: Vector2 = pea_pkt.get_global_transform_with_canvas().affine_inverse() * Vector2(-1.0, -1.0)
		pea_pkt._gui_input(_make_mouse_btn(inv_local_neg1, false))
		_expect(_selected_seeds.is_empty(), "iOS (-1, -1) cancelled release must not emit tap seed_selected")

		# Right-click while pressed clears _press_active cleanly so subsequent release is a no-op
		_selected_seeds.clear()
		pea_pkt._gui_input(_make_mouse_btn(Vector2(40.0, 40.0), true))
		var rmb: InputEventMouseButton = InputEventMouseButton.new()
		rmb.button_index = MOUSE_BUTTON_RIGHT
		rmb.pressed = true
		rmb.position = Vector2(40.0, 40.0)
		pea_pkt._gui_input(rmb)
		pea_pkt._gui_input(_make_mouse_btn(Vector2(40.0, 40.0), false))
		_expect(_selected_seeds.is_empty(), "Right-click during press must cancel press cleanly")

		# Active drag cancels automatically when pause/overlay triggers
		_drag_ends.clear()
		pea_pkt._gui_input(_make_mouse_btn(Vector2(40.0, 40.0), true))
		pea_pkt._gui_input(_make_mouse_motion(Vector2(40.0, 80.0)))
		_expect(pea_pkt.is_dragging(), "Peashooter packet must be dragging before pause")
		bus.emit_signal(&"pause_toggled", true)
		_expect(not pea_pkt.is_dragging(), "Pause must cancel active seed packet drag")
		_expect(_drag_ends.size() == 1 and (_drag_ends[0].get("cancelled", false) as bool), "Pause drag cancel must emit seed_drag_ended(cancelled=true)")

		# Cooldown curtain update & interaction block
		bus.emit_signal(&"seed_cooldown_updated", "peashooter", 3.75, 7.5)
		_expect(pea_pkt.is_on_cooldown(), "Peashooter must report on cooldown")
		_expect(is_equal_approx(pea_pkt.get_cooldown_ratio(), 0.5), "Peashooter cooldown ratio must be 0.5")
		_selected_seeds.clear()
		pea_pkt._gui_input(_make_mouse_btn(Vector2(40.0, 40.0), true))
		pea_pkt._gui_input(_make_mouse_btn(Vector2(40.0, 40.0), false))
		_expect(_selected_seeds.is_empty(), "SeedPacket on cooldown must ignore tap activation")
		bus.emit_signal(&"seed_cooldown_updated", "peashooter", 0.0, 7.5)
		_expect(not pea_pkt.is_on_cooldown(), "Cooldown 0 must clear cooldown state")

		# Unaffordable check
		bus.emit_signal(&"sun_changed", 25, -475)
		_expect(not pea_pkt.is_affordable(), "Peashooter (100 sun) must be unaffordable at 25 sun")
		bus.emit_signal(&"sun_changed", 500, 475)
		_expect(pea_pkt.is_affordable(), "Peashooter must be affordable again at 500 sun")

	# Shovel toggle + Audio Mute toggle + DragGhost + iOS HUD blocking hit-test (A2/A8)
	_shovel_events.clear()
	hud.trigger_shovel_press()
	_expect(hud.is_shovel_active() and _shovel_events == [true], "Shovel press must activate shovel")
	hud.trigger_shovel_press()
	_expect(not hud.is_shovel_active() and _shovel_events == [true, false], "Second shovel press must deactivate shovel")

	_mute_events.clear()
	hud.trigger_mute_press()
	_expect(hud.is_audio_muted() and _mute_events == [true], "Mute button press must emit audio_mute_toggled(true)")
	hud.trigger_mute_press()
	_expect(not hud.is_audio_muted() and _mute_events == [true, false], "Second mute press must unmute audio")

	# Floating DragGhost feedback during seed & plant food drags
	_expect(not hud.is_drag_ghost_visible(), "DragGhost must start hidden")
	bus.emit_signal(&"seed_drag_started", "peashooter", 0, Vector2(260.0, 420.0))
	_expect(hud.is_drag_ghost_visible(), "DragGhost must appear on seed_drag_started")
	bus.emit_signal(&"seed_drag_moved", "peashooter", 0, Vector2(400.0, 420.0))
	bus.emit_signal(&"seed_drag_ended", "peashooter", 0, Vector2(400.0, 420.0), false)
	_expect(not hud.is_drag_ghost_visible(), "DragGhost must hide on seed_drag_ended")
	bus.emit_signal(&"plant_food_drag_started", 0, Vector2(260.0, 920.0))
	_expect(hud.is_drag_ghost_visible(), "DragGhost must appear on plant_food_drag_started")
	bus.emit_signal(&"plant_food_drag_ended", 0, Vector2(400.0, 620.0), true)
	_expect(not hud.is_drag_ghost_visible(), "DragGhost must hide on plant_food_drag_ended")

	# A2 regression: blocking HUD controls hit-test prevents iOS ScreenTouch fall-through to TouchInputController
	var shovel_btn: Button = hud.get_node_or_null("SafeAreaRoot/ActionButtonsRow/ShovelButton") as Button
	_expect(shovel_btn != null, "ShovelButton must exist")
	if shovel_btn != null:
		var shovel_center_vp: Vector2 = shovel_btn.get_global_transform_with_canvas() * (shovel_btn.custom_minimum_size * 0.5)
		_expect(hud.is_point_over_blocking_hud(shovel_center_vp), "A2 regression: ShovelButton center must be detected as blocking HUD")
	_expect(not hud.is_point_over_blocking_hud(Vector2(960.0, 540.0)), "Open center lawn tile must not be flagged as blocking HUD")

	# 2x Fast-Forward & Reset on Pause / Almanac / Level End
	_speed_events.clear()
	hud.trigger_speed_press()
	_expect(is_equal_approx(Engine.time_scale, 2.0) and is_equal_approx(hud.get_speed_multiplier(), 2.0), "2x button must set Engine.time_scale = 2.0")
	hud.reset_speed_to_normal()
	_expect(is_equal_approx(Engine.time_scale, 1.0) and is_equal_approx(hud.get_speed_multiplier(), 1.0), "reset_speed_to_normal must restore 1.0")

	hud.trigger_speed_press()
	_expect(is_equal_approx(Engine.time_scale, 2.0), "Speed must toggle back to 2.0")
	_almanac_open_events.clear()
	hud.trigger_almanac_press()
	_expect(is_equal_approx(Engine.time_scale, 1.0), "Opening Almanac from HUD must reset Engine.time_scale to 1.0")
	_expect(_almanac_open_events == ["fusions"], "Almanac button must emit almanac_open_requested('fusions', '')")

	hud.trigger_speed_press()
	_level_select_req_count = 0
	hud.trigger_levels_press()
	_expect(is_equal_approx(Engine.time_scale, 1.0), "Opening Levels/Pause must reset Engine.time_scale to 1.0")
	_expect(paused, "Levels/Pause button must pause SceneTree")
	_expect(_level_select_req_count == 1, "Levels button must emit level_select_requested")
	paused = false

	# 2x Fast-Forward is blocked while paused
	paused = true
	hud.trigger_speed_press()
	_expect(is_equal_approx(Engine.time_scale, 1.0), "2x speed toggle must be ignored while SceneTree is paused")
	paused = false

	# Sun delta label must sit cleanly outside SunCounterCard (to the right in open sky strip, no overlap)
	var sun_card_node: Control = hud.get_node_or_null("SafeAreaRoot/SunCounterCard") as Control
	var sun_delta_node: Control = hud.get_node_or_null("SafeAreaRoot/SunDeltaLabel") as Control
	_expect(sun_card_node != null and sun_delta_node != null, "SunCounterCard and SunDeltaLabel must exist")
	if sun_card_node != null and sun_delta_node != null:
		_expect(sun_delta_node.offset_left > sun_card_node.offset_right, "SunDeltaLabel must sit cleanly right of SunCounterCard so it never overlaps sun digits")

	# Bottom-Left PvZ2 Plant Food Tray: count (0..4), tap-to-select, continuous drag, cancel on pause
	var pf_tray: PlantFoodTray = hud.get_plant_food_tray()
	_expect(pf_tray != null, "HUD must create Bottom-Left PlantFoodTray")
	if pf_tray != null:
		bus.emit_signal(&"plant_food_changed", 0, 4)
		_expect(pf_tray.get_count() == 0 and pf_tray.get_max_count() == 4, "PlantFoodTray must show 0/4")
		_pf_selected_events.clear()
		pf_tray._gui_input(_make_mouse_btn(Vector2(60.0, 60.0), true))
		pf_tray._gui_input(_make_mouse_btn(Vector2(60.0, 60.0), false))
		_expect(_pf_selected_events.is_empty(), "Empty PlantFoodTray (0/4) must ignore tap activation")

		bus.emit_signal(&"plant_food_changed", 2, 4)
		_expect(pf_tray.get_count() == 2, "PlantFoodTray must update to 2/4 on plant_food_changed")
		pf_tray._gui_input(_make_mouse_btn(Vector2(60.0, 60.0), true))
		pf_tray._gui_input(_make_mouse_btn(Vector2(62.0, 62.0), false))
		_expect(_pf_selected_events == [true] and pf_tray.is_selected(), "Tap on filled PlantFoodTray must emit plant_food_selected(true)")
		pf_tray._gui_input(_make_mouse_btn(Vector2(60.0, 60.0), true))
		pf_tray._gui_input(_make_mouse_btn(Vector2(60.0, 60.0), false))
		_expect(_pf_selected_events == [true, false] and not pf_tray.is_selected(), "Second tap on PlantFoodTray must deselect")

		# Continuous drag on PlantFoodTray
		_pf_selected_events.clear()
		_pf_drag_starts.clear()
		_pf_drag_moves.clear()
		_pf_drag_ends.clear()
		pf_tray._gui_input(_make_mouse_btn(Vector2(60.0, 60.0), true))
		pf_tray._gui_input(_make_mouse_motion(Vector2(140.0, 60.0)))
		pf_tray._gui_input(_make_mouse_motion(Vector2(420.0, 300.0)))
		pf_tray._gui_input(_make_mouse_btn(Vector2(420.0, 300.0), false))
		_expect(_pf_selected_events.is_empty(), "Plant Food drag must suppress tap selection")
		_expect(_pf_drag_starts.size() == 1 and _pf_drag_moves.size() == 1 and _pf_drag_ends.size() == 1, "Plant Food drag must emit started/moved/ended lifecycle")
		var pf_end_cancel_raw: Variant = _pf_drag_ends[0].get("cancelled", true)
		var pf_end_cancel: bool = (pf_end_cancel_raw as bool) if (pf_end_cancel_raw is bool) else true
		_expect(not pf_end_cancel, "Normal Plant Food drop must set cancelled=false")

		# Pause cancels active Plant Food drag
		_pf_drag_ends.clear()
		pf_tray._gui_input(_make_mouse_btn(Vector2(60.0, 60.0), true))
		pf_tray._gui_input(_make_mouse_motion(Vector2(120.0, 60.0)))
		_expect(pf_tray.is_dragging(), "PlantFoodTray must enter dragging state")
		bus.emit_signal(&"pause_toggled", true)
		_expect(not pf_tray.is_dragging(), "Pause must cancel active PlantFoodTray drag")
		var pf_pause_cancel_raw: Variant = _pf_drag_ends[0].get("cancelled", false) if not _pf_drag_ends.is_empty() else false
		var pf_pause_cancel: bool = (pf_pause_cancel_raw as bool) if (pf_pause_cancel_raw is bool) else false
		_expect(_pf_drag_ends.size() == 1 and pf_pause_cancel, "Pause Plant Food cancel must emit cancelled=true")

		# Plant Food activated clears selection
		bus.emit_signal(&"plant_food_selected", true)
		_expect(pf_tray.is_selected(), "External plant_food_selected(true) must select tray")
		bus.emit_signal(&"plant_food_activated", 1, "peashooter", 0, 0)
		_expect(not pf_tray.is_selected(), "plant_food_activated must clear tray selection")

		# B1 regression on PlantFoodTray: emulated mouse press BEFORE native touch must not lock _press_active
		_pf_selected_events.clear()
		var pf_emu_press: InputEventMouseButton = _make_mouse_btn(Vector2(60.0, 60.0), true)
		pf_emu_press.device = InputEvent.DEVICE_ID_EMULATION
		pf_tray._gui_input(pf_emu_press)
		_expect(not pf_tray.is_press_active(), "B1 regression: DEVICE_ID_EMULATION mouse press must be ignored on PlantFoodTray")
		pf_tray._gui_input(_make_touch(1, Vector2(60.0, 60.0), true))
		pf_tray._gui_input(_make_touch(1, Vector2(60.0, 60.0), false))
		_expect(not pf_tray.is_press_active() and _pf_selected_events == [true], "B1 regression: PlantFoodTray native tap must complete without locking")

		# B2 regression: spending last leaf stops infinite _pulse_tween and restores modulate
		_expect(pf_tray.is_pulse_active(), "Selected PlantFoodTray must have active selection pulse")
		bus.emit_signal(&"plant_food_changed", 0, 4)
		_expect(not pf_tray.is_selected(), "Count dropping to 0 must clear selection")
		_expect(not pf_tray.is_pulse_active(), "B2 regression: count dropping to 0 must kill infinite _pulse_tween")
		_expect(pf_tray.modulate.is_equal_approx(Color.WHITE), "B2 regression: empty PlantFoodTray must reset modulate to Color.WHITE")

		# B4 regression: NOTIFICATION_PAUSED cancels active PlantFoodTray drag
		bus.emit_signal(&"plant_food_changed", 2, 4)
		_pf_drag_ends.clear()
		pf_tray._gui_input(_make_mouse_btn(Vector2(60.0, 60.0), true))
		pf_tray._gui_input(_make_mouse_motion(Vector2(120.0, 60.0)))
		_expect(pf_tray.is_dragging(), "PlantFoodTray must be dragging before NOTIFICATION_PAUSED")
		pf_tray.notification(Node.NOTIFICATION_PAUSED)
		_expect(not pf_tray.is_dragging() and _pf_drag_ends.size() == 1, "B4 regression: NOTIFICATION_PAUSED must cancel PlantFoodTray drag")

		# B6 regression: mutual exclusion cancels PlantFoodTray drag when seed selected and vice versa
		if pea_pkt != null:
			_pf_drag_ends.clear()
			pf_tray._gui_input(_make_mouse_btn(Vector2(60.0, 60.0), true))
			pf_tray._gui_input(_make_mouse_motion(Vector2(120.0, 60.0)))
			_expect(pf_tray.is_dragging(), "PlantFoodTray must be dragging before seed_selected")
			bus.emit_signal(&"seed_selected", "peashooter")
			_expect(not pf_tray.is_dragging() and _pf_drag_ends.size() == 1, "B6 regression: seed_selected must cancel active PlantFoodTray drag")

			_drag_ends.clear()
			pea_pkt._gui_input(_make_mouse_btn(Vector2(40.0, 40.0), true))
			pea_pkt._gui_input(_make_mouse_motion(Vector2(90.0, 40.0)))
			_expect(pea_pkt.is_dragging(), "SeedPacket must be dragging before plant_food_selected")
			bus.emit_signal(&"plant_food_selected", true)
			_expect(not pea_pkt.is_dragging() and _drag_ends.size() == 1, "B6 regression: plant_food_selected must cancel active SeedPacket drag")
			bus.emit_signal(&"plant_food_selected", false)

	# B3 + B7 regression: Intro blocking prevents phantom selections, and 'complete' clears intro banner without hiding real wave banners
	bus.emit_signal(&"level_intro_stage_changed", "pan_zombies")
	_expect(hud.is_intro_blocking(), "B3 regression: pan_zombies must enable intro input blocking")
	if pea_pkt != null:
		_selected_seeds.clear()
		pea_pkt._gui_input(_make_mouse_btn(Vector2(40.0, 40.0), true))
		pea_pkt._gui_input(_make_mouse_btn(Vector2(40.0, 40.0), false))
		_expect(_selected_seeds.is_empty() and not pea_pkt.is_selected(), "B3 regression: SeedPacket tap must be blocked during intro")
	_shovel_events.clear()
	hud.trigger_shovel_press()
	_expect(_shovel_events.is_empty() and not hud.is_shovel_active(), "B3 regression: Shovel must be blocked during intro")
	if pf_tray != null:
		_pf_selected_events.clear()
		pf_tray._gui_input(_make_mouse_btn(Vector2(60.0, 60.0), true))
		pf_tray._gui_input(_make_mouse_btn(Vector2(60.0, 60.0), false))
		_expect(_pf_selected_events.is_empty() and not pf_tray.is_selected(), "B3 regression: PlantFoodTray must be blocked during intro")

	# Bold comic "READY..." / "SET..." / "PLANT!" intro banner progression
	bus.emit_signal(&"level_intro_stage_changed", "ready")
	_expect(hud.is_intro_blocking() and hud.is_banner_visible() and hud.get_banner_text() == "READY...", "Intro 'ready' stage must block input and display READY... banner")
	bus.emit_signal(&"level_intro_stage_changed", "set")
	_expect(hud.is_intro_blocking() and hud.is_banner_visible() and hud.get_banner_text() == "SET...", "Intro 'set' stage must block input and display SET... banner")
	bus.emit_signal(&"level_intro_stage_changed", "plant")
	_expect(not hud.is_intro_blocking() and hud.is_banner_visible() and hud.get_banner_text() == "PLANT!", "Intro 'plant' stage must unlock input and display PLANT! banner")
	bus.emit_signal(&"level_intro_stage_changed", "complete")
	_expect(not hud.is_banner_visible(), "Intro 'complete' stage must clear intro banner")

	# B7 regression: 'complete' must NOT hide an active real wave banner
	bus.emit_signal(&"huge_wave_approaching", 10)
	_expect(hud.is_banner_visible() and hud.get_banner_text().contains("HUGE WAVE"), "Huge wave banner must show")
	bus.emit_signal(&"level_intro_stage_changed", "complete")
	_expect(hud.is_banner_visible() and hud.get_banner_text().contains("HUGE WAVE"), "B7 regression: intro 'complete' must not prematurely hide a real wave banner")

	# Level 4 (20 waves, 2 flags) Flag Markers + Right-to-Left Zombie-Head Wave Progress + Banners + Modals
	var level4: LevelData = registry.call(&"get_level", 4) as LevelData
	if level4 != null:
		hud.setup_for_level(level4, 500)
		_expect(hud.get_flag_marker_count() == 2, "20-wave Level 4 must display 2 Flag markers (W10, W20)")
		_expect(is_equal_approx(hud.get_wave_fill_left_anchor(), 1.0), "Right-to-left wave fill must start at anchor_left=1.0")
		_expect(hud.get_zombie_head_anchor_x() >= 0.95, "Zombie head marker must start at right edge of wave bar")

	bus.emit_signal(&"wave_progress_changed", 5, 20, 0.25)
	_expect(hud.get_wave_label_text() == "Wave 5 / 20", "Wave progress must update label to 'Wave 5 / 20'")
	_expect(is_equal_approx(hud.get_wave_fill_left_anchor(), 0.75), "Right-to-left wave fill at 25% must move anchor_left to 0.75")
	_expect(is_equal_approx(hud.get_zombie_head_anchor_x(), 0.75), "Zombie head marker at 25% must march left to 0.75")
	bus.emit_signal(&"wave_progress_changed", 20, 20, 1.0)
	_expect(is_equal_approx(hud.get_wave_fill_left_anchor(), 0.0), "Right-to-left wave fill at 100% must reach anchor_left=0.0")
	_expect(hud.get_zombie_head_anchor_x() <= 0.05, "Zombie head marker at 100% must reach far-left edge")
	bus.emit_signal(&"huge_wave_approaching", 10)
	_expect(hud.get_banner_text().contains("HUGE WAVE"), "huge_wave_approaching must set Huge Wave banner text")
	bus.emit_signal(&"final_wave_approaching")
	_expect(hud.get_banner_text().contains("FINAL WAVE"), "final_wave_approaching must set Final Wave banner text")

	hud.trigger_speed_press()
	bus.emit_signal(&"level_completed", 1, PackedStringArray(["peashooter"]))
	_expect(is_equal_approx(Engine.time_scale, 1.0), "level_completed must reset Engine.time_scale to 1.0")
	_expect(hud.is_modal_visible(), "level_completed must display Victory modal")
	_expect(hud.is_point_over_blocking_hud(Vector2(960.0, 540.0)), "A2 regression: open Victory modal must block lawn ScreenTouch events")

	hud.setup_for_level(level1, 500)
	_expect(not hud.is_modal_visible(), "setup_for_level must hide previous modal")
	hud.trigger_speed_press()
	bus.emit_signal(&"level_failed", 1, 2)
	_expect(is_equal_approx(Engine.time_scale, 1.0), "level_failed must reset Engine.time_scale to 1.0")
	_expect(hud.is_modal_visible(), "level_failed must display Defeat modal")

	root.remove_child(hud)
	hud.free()


func _test_fusion_almanac(registry: Node) -> void:
	registry.call(&"reset_almanac_state")
	var almanac_node: Node = ALMANAC_SCENE.instantiate()
	var almanac: FusionAlmanacController = almanac_node as FusionAlmanacController
	_expect(almanac != null, "fusion_almanac.tscn root must be FusionAlmanacController")
	if almanac == null:
		almanac_node.free()
		return
	root.add_child(almanac)

	_expect(almanac.process_mode == Node.PROCESS_MODE_ALWAYS, "FusionAlmanac must use PROCESS_MODE_ALWAYS")
	var safe_root: SafeAreaContainer = almanac.get_node_or_null("SafeAreaRoot") as SafeAreaContainer
	_expect(safe_root != null, "FusionAlmanac must wrap content inside SafeAreaContainer")

	Engine.time_scale = 2.0
	paused = false
	# Double-open idempotency: calling open_almanac twice when unpaused must still unpause on close
	almanac.open_almanac("fusions", "")
	_expect(almanac.visible, "open_almanac must show FusionAlmanac")
	_expect(paused, "open_almanac must pause SceneTree")
	_expect(is_equal_approx(Engine.time_scale, 1.0), "open_almanac must reset Engine.time_scale to 1.0")
	almanac.open_almanac("fusions", "recipe_pea_nut")
	_expect(almanac.get_active_tab() == "fusions", "Double open_almanac must keep tab synced")
	var expected_recipes: Array = registry.call(&"get_all_recipes") as Array
	_expect(expected_recipes.size() >= 24, "Registry must expose all >= 24 fusion recipes, got %d" % expected_recipes.size())
	_expect(almanac.get_listed_item_count() == expected_recipes.size(), "Fusions tab must list all %d recipes, got %d" % [expected_recipes.size(), almanac.get_listed_item_count()])
	var almanac_scroll: ScrollContainer = almanac.get_node_or_null("SafeAreaRoot/AlmanacBookPanel/VBoxContainer/BookBodySplit/LeftIndexPage/ScrollContainer") as ScrollContainer
	if almanac_scroll != null:
		_expect(almanac_scroll.scroll_deadzone >= 16, "Almanac ScrollContainer must set mobile touch scroll_deadzone >= 16")

	# B2 regression: clicking an actual list button inside Almanac must not synchronously free itself during pressed signal
	var entry_list: Node = almanac.get_node_or_null("SafeAreaRoot/AlmanacBookPanel")
	var clicked_btn: Button = _find_first_button_in_container(almanac.get_node_or_null("SafeAreaRoot/AlmanacBookPanel/VBoxContainer/BookBodySplit/LeftIndexPage") as Node)
	if clicked_btn == null:
		clicked_btn = _find_first_button_by_class(almanac.get_node_or_null("SafeAreaRoot") as Node, "EntryList")
	_expect(entry_list != null and clicked_btn != null, "Almanac EntryList must contain clickable entry buttons")
	if clicked_btn != null:
		clicked_btn.pressed.emit()
		_expect(is_instance_valid(clicked_btn), "B2 regression: clicked Almanac button must use queue_free(), not synchronous free() during signal emission")

	almanac.set_show_all_spoilers(true)
	_expect(almanac.is_showing_all_spoilers(), "Spoiler toggle must update state")

	almanac.set_active_tab("plants", "pea_sunflower")
	_expect(almanac.get_active_tab() == "plants" and almanac.get_selected_id() == "pea_sunflower", "Plants tab must focus requested plant")
	var expected_plants: Array = registry.call(&"get_all_plants") as Array
	_expect(expected_plants.size() >= 25, "Registry must expose all >= 25 plants, got %d" % expected_plants.size())
	_expect(almanac.get_listed_item_count() == expected_plants.size(), "Plants tab must list all %d plants, got %d" % [expected_plants.size(), almanac.get_listed_item_count()])

	almanac.set_active_tab("zombies", "peashooter_zombie")
	_expect(almanac.get_active_tab() == "zombies" and almanac.get_selected_id() == "peashooter_zombie", "Zombies tab must focus requested zombie")
	var expected_zombies: Array = registry.call(&"get_all_zombies") as Array
	_expect(almanac.get_listed_item_count() == expected_zombies.size(), "Zombies tab must list all %d zombies" % expected_zombies.size())
	var lineage_panel: Node = almanac.find_child("ZombieLineagePanel", true, false)
	_expect(lineage_panel != null, "Hybrid zombie detail must display ZombieLineagePanel")
	almanac.set_zombie_filter("hybrid")
	_expect(almanac.get_zombie_filter() == "hybrid" and almanac.get_listed_item_count() >= 6, "Hybrid zombie filter must list >= 6 hybrid zombies, got %d" % almanac.get_listed_item_count())
	almanac.set_zombie_filter("classic")
	_expect(almanac.get_zombie_filter() == "classic" and almanac.get_listed_item_count() >= 5, "Classic zombie filter must list >= 5 classic zombies, got %d" % almanac.get_listed_item_count())
	almanac.set_zombie_filter("all")
	_expect(almanac.get_listed_item_count() == expected_zombies.size(), "All zombie filter must restore full zombie roster")

	# Discovery + Atomic Save/Overwrite/Load roundtrip via user://almanac_save.json
	registry.call(&"reset_almanac_state")
	var newly_disc_raw: Variant = registry.call(&"mark_fusion_discovered", "recipe_pea_sunflower")
	var newly_disc: bool = newly_disc_raw is bool and (newly_disc_raw as bool)
	_expect(newly_disc, "mark_fusion_discovered('recipe_pea_sunflower') must succeed")
	var save_err1: Error = almanac.save_almanac_state()
	var save_err2: Error = almanac.save_almanac_state()
	_expect(save_err1 == OK and save_err2 == OK, "Atomic save_almanac_state() must succeed on initial write and overwrite")
	_expect(not FileAccess.file_exists(FusionAlmanacController.ALMANAC_SAVE_PATH + ".tmp"), "Atomic save must leave no stray .tmp file")
	registry.call(&"reset_almanac_state")
	var after_reset_raw: Variant = registry.call(&"is_fusion_discovered", "recipe_pea_sunflower")
	var after_reset: bool = after_reset_raw is bool and (after_reset_raw as bool)
	_expect(not after_reset, "reset_almanac_state must clear discovery")
	var loaded_ok: bool = almanac.load_almanac_state()
	_expect(loaded_ok, "load_almanac_state() must reload cleanly")
	var after_load_raw: Variant = registry.call(&"is_fusion_discovered", "recipe_pea_sunflower")
	var after_load: bool = after_load_raw is bool and (after_load_raw as bool)
	_expect(after_load, "Reloaded save must restore discovered recipe")

	_almanac_closed_count = 0
	almanac.close_almanac()
	_expect(not almanac.visible, "close_almanac must hide FusionAlmanac")
	_expect(not paused, "Double-opened standalone Almanac must still unpause SceneTree on close")
	_expect(_almanac_closed_count == 1, "close_almanac must emit EventBus.almanac_closed")

	root.remove_child(almanac)
	almanac.free()


func _test_level_select(registry: Node) -> void:
	var ls_node: Node = LEVEL_SELECT_SCENE.instantiate()
	var ls: LevelSelectController = ls_node as LevelSelectController
	_expect(ls != null, "level_select_overlay.tscn root must be LevelSelectController")
	if ls == null:
		ls_node.free()
		return
	root.add_child(ls)

	_expect(ls.process_mode == Node.PROCESS_MODE_ALWAYS, "LevelSelectOverlay must use PROCESS_MODE_ALWAYS")
	var safe_root: SafeAreaContainer = ls.get_node_or_null("SafeAreaRoot") as SafeAreaContainer
	_expect(safe_root != null, "LevelSelectOverlay must wrap content inside SafeAreaContainer")
	var levels_scroll: ScrollContainer = ls.get_node_or_null("SafeAreaRoot/LevelSelectPanel/VBoxContainer/LevelsScroll") as ScrollContainer
	if levels_scroll != null:
		_expect(levels_scroll.scroll_deadzone >= 16, "LevelSelect ScrollContainer must set mobile touch scroll_deadzone >= 16")

	ls.open_menu(false)
	_expect(ls.visible and not ls.is_close_button_visible(), "open_menu(false) must hide Resume/Close button")
	ls.open_menu(true)
	_expect(ls.visible and ls.is_close_button_visible(), "open_menu(true) must show Resume/Close button")
	var all_levels: Array = registry.call(&"get_all_levels") as Array
	_expect(ls.get_displayed_level_count() == all_levels.size(), "LevelSelect must display all %d levels" % all_levels.size())
	_expect(ls.get_displayed_level_count() >= 5, "LevelSelect must show all 5 Adventure Levels")

	ls.mark_level_cleared(1)
	_expect(ls.is_level_cleared(1), "mark_level_cleared(1) must mark Level 1 cleared")

	_level_start_events.clear()
	ls.trigger_play_level(3)
	_expect(not ls.visible, "Selecting Play Level must hide LevelSelectOverlay")
	_expect(not paused, "Selecting Play Level must unpause SceneTree")
	_expect(_level_start_events == [3], "Selecting Play Level 3 must emit EventBus.level_start_requested(3)")

	ls.open_menu(true)
	ls.close_menu()
	_expect(not ls.visible and not paused, "close_menu must hide overlay and unpause")

	root.remove_child(ls)
	ls.free()


func _test_overlay_cancel_priority() -> void:
	# Verify ui_cancel closes ONLY topmost overlay (Almanac -> LevelSelect) regardless of sibling order
	var layer: CanvasLayer = CanvasLayer.new()
	root.add_child(layer)
	var almanac: FusionAlmanacController = ALMANAC_SCENE.instantiate() as FusionAlmanacController
	var ls: LevelSelectController = LEVEL_SELECT_SCENE.instantiate() as LevelSelectController
	# Intentionally add Almanac BEFORE LevelSelect to prove sibling check protects LevelSelect!
	layer.add_child(almanac)
	layer.add_child(ls)

	ls.open_menu(true)
	almanac.open_almanac("fusions", "")
	_expect(ls.visible and almanac.visible and paused, "Both LevelSelect and Almanac must be open and paused")

	var cancel_ev: InputEventAction = InputEventAction.new()
	cancel_ev.action = &"ui_cancel"
	cancel_ev.pressed = true
	ls._unhandled_input(cancel_ev)
	_expect(ls.visible and almanac.visible, "LevelSelect must not consume ui_cancel while Almanac is visible on top")
	almanac._unhandled_input(cancel_ev)
	_expect(not almanac.visible and ls.visible and paused, "Almanac ui_cancel must close only Almanac and keep LevelSelect open & paused")

	ls._unhandled_input(cancel_ev)
	_expect(not ls.visible and not paused, "Second ui_cancel must close LevelSelect and unpause")

	root.remove_child(layer)
	layer.free()


func _find_first_button_in_container(node: Node) -> Button:
	if node == null:
		return null
	if node is Button:
		return node as Button
	for child: Node in node.get_children():
		var found: Button = _find_first_button_in_container(child)
		if found != null:
			return found
	return null


func _find_first_button_by_class(node: Node, target_name: String) -> Button:
	if node == null:
		return null
	if node.name == target_name:
		return _find_first_button_in_container(node)
	for child: Node in node.get_children():
		var found: Button = _find_first_button_by_class(child, target_name)
		if found != null:
			return found
	return null


func _connect_test_listeners(bus: Node) -> void:
	bus.connect(&"seed_selected", _on_seed_selected)
	bus.connect(&"seed_selection_cleared", _on_seed_selection_cleared)
	bus.connect(&"seed_drag_started", _on_seed_drag_started)
	bus.connect(&"seed_drag_moved", _on_seed_drag_moved)
	bus.connect(&"seed_drag_ended", _on_seed_drag_ended)
	bus.connect(&"shovel_toggled", _on_shovel_toggled)
	bus.connect(&"game_speed_changed", _on_game_speed_changed)
	bus.connect(&"almanac_open_requested", _on_almanac_open_requested)
	bus.connect(&"almanac_closed", _on_almanac_closed)
	bus.connect(&"level_start_requested", _on_level_start_requested)
	bus.connect(&"level_select_requested", _on_level_select_requested)
	bus.connect(&"pause_toggled", _on_pause_toggled)
	bus.connect(&"sun_hud_target_updated", _on_sun_hud_target_updated)
	bus.connect(&"plant_food_hud_target_updated", _on_pf_hud_target_updated)
	bus.connect(&"plant_food_selected", _on_pf_selected)
	bus.connect(&"plant_food_drag_started", _on_pf_drag_started)
	bus.connect(&"plant_food_drag_moved", _on_pf_drag_moved)
	bus.connect(&"plant_food_drag_ended", _on_pf_drag_ended)
	bus.connect(&"audio_mute_toggled", _on_audio_mute_toggled)


func _disconnect_test_listeners(bus: Node) -> void:
	bus.disconnect(&"seed_selected", _on_seed_selected)
	bus.disconnect(&"seed_selection_cleared", _on_seed_selection_cleared)
	bus.disconnect(&"seed_drag_started", _on_seed_drag_started)
	bus.disconnect(&"seed_drag_moved", _on_seed_drag_moved)
	bus.disconnect(&"seed_drag_ended", _on_seed_drag_ended)
	bus.disconnect(&"shovel_toggled", _on_shovel_toggled)
	bus.disconnect(&"game_speed_changed", _on_game_speed_changed)
	bus.disconnect(&"almanac_open_requested", _on_almanac_open_requested)
	bus.disconnect(&"almanac_closed", _on_almanac_closed)
	bus.disconnect(&"level_start_requested", _on_level_start_requested)
	bus.disconnect(&"level_select_requested", _on_level_select_requested)
	bus.disconnect(&"pause_toggled", _on_pause_toggled)
	bus.disconnect(&"sun_hud_target_updated", _on_sun_hud_target_updated)
	bus.disconnect(&"plant_food_hud_target_updated", _on_pf_hud_target_updated)
	bus.disconnect(&"plant_food_selected", _on_pf_selected)
	bus.disconnect(&"plant_food_drag_started", _on_pf_drag_started)
	bus.disconnect(&"plant_food_drag_moved", _on_pf_drag_moved)
	bus.disconnect(&"plant_food_drag_ended", _on_pf_drag_ended)
	bus.disconnect(&"audio_mute_toggled", _on_audio_mute_toggled)


func _on_seed_selected(plant_id: String) -> void:
	_selected_seeds.append(plant_id)


func _on_seed_selection_cleared() -> void:
	_selection_cleared_count += 1


func _on_seed_drag_started(plant_id: String, pointer_index: int, vp_pos: Vector2) -> void:
	_drag_starts.append({"plant_id": plant_id, "pointer_index": pointer_index, "pos": vp_pos})


func _on_seed_drag_moved(plant_id: String, pointer_index: int, vp_pos: Vector2) -> void:
	_drag_moves.append({"plant_id": plant_id, "pointer_index": pointer_index, "pos": vp_pos})


func _on_seed_drag_ended(plant_id: String, pointer_index: int, vp_pos: Vector2, cancelled: bool) -> void:
	_drag_ends.append({"plant_id": plant_id, "pointer_index": pointer_index, "pos": vp_pos, "cancelled": cancelled})


func _on_shovel_toggled(is_active: bool) -> void:
	_shovel_events.append(is_active)


func _on_game_speed_changed(mult: float) -> void:
	_speed_events.append(mult)


func _on_almanac_open_requested(initial_tab: String, _focus_id: String) -> void:
	_almanac_open_events.append(initial_tab)


func _on_almanac_closed() -> void:
	_almanac_closed_count += 1


func _on_level_start_requested(level_number: int) -> void:
	_level_start_events.append(level_number)


func _on_level_select_requested() -> void:
	_level_select_req_count += 1


func _on_pause_toggled(is_paused: bool) -> void:
	_pause_events.append(is_paused)


func _on_sun_hud_target_updated(pos: Vector2) -> void:
	_sun_hud_targets.append(pos)


func _on_pf_hud_target_updated(pos: Vector2) -> void:
	_pf_hud_targets.append(pos)


func _on_pf_selected(is_active: bool) -> void:
	_pf_selected_events.append(is_active)


func _on_pf_drag_started(pointer_index: int, vp_pos: Vector2) -> void:
	_pf_drag_starts.append({"pointer_index": pointer_index, "pos": vp_pos})


func _on_pf_drag_moved(pointer_index: int, vp_pos: Vector2) -> void:
	_pf_drag_moves.append({"pointer_index": pointer_index, "pos": vp_pos})


func _on_pf_drag_ended(pointer_index: int, vp_pos: Vector2, cancelled: bool) -> void:
	_pf_drag_ends.append({"pointer_index": pointer_index, "pos": vp_pos, "cancelled": cancelled})


func _on_audio_mute_toggled(is_muted: bool) -> void:
	_mute_events.append(is_muted)


func _make_mouse_btn(pos: Vector2, pressed_state: bool) -> InputEventMouseButton:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed_state
	ev.position = pos
	return ev


func _make_mouse_motion(pos: Vector2) -> InputEventMouseMotion:
	var ev: InputEventMouseMotion = InputEventMouseMotion.new()
	ev.position = pos
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	return ev


func _make_touch(index: int, pos: Vector2, pressed_state: bool) -> InputEventScreenTouch:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = pressed_state
	return ev


func _make_touch_drag(index: int, pos: Vector2) -> InputEventScreenDrag:
	var ev: InputEventScreenDrag = InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	return ev


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL UI CHECKS PASSED (%d checks)" % _checks)
		quit(0)
	else:
		for f: String in _failures:
			push_error("UI TEST FAIL: %s" % f)
		quit(1)
