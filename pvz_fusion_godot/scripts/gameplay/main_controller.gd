class_name MainController
extends Node

## Top-level Phase 4 composition controller (root of res://scenes/world/main.tscn).
## Connects LawnController (Node2D world), HudController, LevelSelectController,
## FusionAlmanacController (CanvasLayer UI), and SfxSynthesizer exclusively via
## EventBus signals and FusionRegistry.
##
## Runs with PROCESS_MODE_ALWAYS so level transitions, pause, Almanac, and Level Select
## remain responsive while the Lawn simulation subtree is paused.

const DEFAULT_START_LEVEL: int = 1

var _lawn: LawnController = null
var _hud: HudController = null
var _level_select: LevelSelectController = null
var _almanac: FusionAlmanacController = null
var _sfx: SfxSynthesizer = null

var _current_level_number: int = DEFAULT_START_LEVEL
var _signals_connected: bool = false
var _auto_start_on_ready: bool = true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_resolve_children()
	_ensure_catalog_loaded()
	_connect_event_bus()
	if _almanac != null:
		_almanac.load_almanac_state()
	if _lawn != null:
		_lawn.prewarm_vfx()
	if _auto_start_on_ready:
		start_level(DEFAULT_START_LEVEL)


func _resolve_children() -> void:
	if _lawn == null:
		_lawn = get_node_or_null("Lawn") as LawnController
	if _hud == null:
		_hud = get_node_or_null("HudLayer/HUD") as HudController
	if _level_select == null:
		_level_select = get_node_or_null("OverlayLayer/LevelSelect") as LevelSelectController
	if _almanac == null:
		_almanac = get_node_or_null("OverlayLayer/FusionAlmanac") as FusionAlmanacController
	if _sfx == null:
		_sfx = get_node_or_null("SfxSynthesizer") as SfxSynthesizer


func _exit_tree() -> void:
	_disconnect_event_bus()
	if not is_equal_approx(Engine.time_scale, 1.0):
		Engine.time_scale = 1.0
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null and tree.paused:
			tree.paused = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _almanac != null:
			_almanac.save_almanac_state()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		handle_application_backgrounded()


## Safe iOS/mobile backgrounding handler: persists Almanac progress, resets 2x speed,
## pauses simulation, and surfaces the Pause/Resume overlay unless another modal is open.
func handle_application_backgrounded() -> void:
	_resolve_children()
	if _almanac != null:
		_almanac.save_almanac_state()
	if _hud != null:
		_hud.reset_speed_to_normal()
	else:
		Engine.time_scale = 1.0
	if _lawn != null:
		var touch: TouchInputController = _lawn.get_touch_input()
		if touch != null:
			touch.cancel_pointer()
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var modal_open: bool = _hud != null and _hud.is_modal_visible()
	var almanac_open: bool = _almanac != null and _almanac.visible
	var level_select_open: bool = _level_select != null and _level_select.visible
	if not modal_open and not almanac_open and not level_select_open:
		tree.paused = true
		var bus: Node = _get_event_bus()
		if bus != null and bus.has_signal(&"pause_toggled"):
			bus.emit_signal(&"pause_toggled", true)
		if _level_select != null:
			_level_select.open_menu(true)


# ------------------------------------------------------------------------------
# Public Control API
# ------------------------------------------------------------------------------

func start_level(level_number: int) -> void:
	_resolve_children()
	_ensure_catalog_loaded()
	var reg: Node = _get_registry()
	if reg == null:
		push_error("MainController.start_level: FusionRegistry not available.")
		return

	var target_num: int = level_number
	var level_raw: Variant = reg.call(&"get_level", target_num)
	if not (level_raw is LevelData):
		target_num = DEFAULT_START_LEVEL
		level_raw = reg.call(&"get_level", target_num)
	if not (level_raw is LevelData):
		push_error("MainController.start_level: no valid LevelData found for level %d." % level_number)
		return
	var level_data: LevelData = level_raw as LevelData

	_current_level_number = level_data.level_number

	# Dismiss overlays and restore normal simulation speed before starting level.
	if _almanac != null and _almanac.visible:
		_almanac.close_almanac()
	if _level_select != null and _level_select.visible:
		_level_select.close_menu()

	if _hud != null:
		_hud.reset_speed_to_normal()
	else:
		Engine.time_scale = 1.0

	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			tree.paused = false

	# Clear transient selection state (seed, shovel, Plant Food) before switching levels.
	var bus: Node = _get_event_bus()
	if bus != null:
		if bus.has_signal(&"plant_food_selected"):
			bus.emit_signal(&"plant_food_selected", false)
		if bus.has_signal(&"seed_selection_cleared"):
			bus.emit_signal(&"seed_selection_cleared")
		if bus.has_signal(&"shovel_toggled"):
			bus.emit_signal(&"shovel_toggled", false)

	# Initialize HUD before LawnController emits initial cooldown, Plant Food & level_loaded signals.
	if _hud != null:
		_hud.setup_for_level(level_data, level_data.starting_sun)
	if _lawn != null:
		_lawn.start_level(level_data.level_number)


func skip_intro() -> void:
	_resolve_children()
	if _lawn != null:
		_lawn.skip_level_intro()


func set_intro_enabled(enabled: bool, allow_in_headless: bool = false) -> void:
	_resolve_children()
	if _lawn != null:
		_lawn.set_intro_enabled(enabled, allow_in_headless)


func get_current_level_number() -> int:
	return _current_level_number


func get_lawn() -> LawnController:
	_resolve_children()
	return _lawn


func get_hud() -> HudController:
	_resolve_children()
	return _hud


func get_almanac() -> FusionAlmanacController:
	_resolve_children()
	return _almanac


func get_level_select() -> LevelSelectController:
	_resolve_children()
	return _level_select


func get_sfx() -> SfxSynthesizer:
	_resolve_children()
	return _sfx


# ------------------------------------------------------------------------------
# EventBus Wiring
# ------------------------------------------------------------------------------

func _connect_event_bus() -> void:
	if _signals_connected:
		return
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	_signals_connected = true
	bus.connect(&"level_start_requested", _on_level_start_requested)
	bus.connect(&"level_retry_requested", _on_level_retry_requested)
	bus.connect(&"level_select_requested", _on_level_select_requested)
	bus.connect(&"almanac_open_requested", _on_almanac_open_requested)
	bus.connect(&"almanac_closed", _on_almanac_closed)
	bus.connect(&"level_completed", _on_level_completed)
	bus.connect(&"level_failed", _on_level_failed)
	bus.connect(&"pause_toggled", _on_pause_toggled)


func _disconnect_event_bus() -> void:
	if not _signals_connected:
		return
	_signals_connected = false
	var bus: Node = _get_event_bus()
	if bus == null or not is_instance_valid(bus):
		return
	_safe_disconnect(bus, &"level_start_requested", _on_level_start_requested)
	_safe_disconnect(bus, &"level_retry_requested", _on_level_retry_requested)
	_safe_disconnect(bus, &"level_select_requested", _on_level_select_requested)
	_safe_disconnect(bus, &"almanac_open_requested", _on_almanac_open_requested)
	_safe_disconnect(bus, &"almanac_closed", _on_almanac_closed)
	_safe_disconnect(bus, &"level_completed", _on_level_completed)
	_safe_disconnect(bus, &"level_failed", _on_level_failed)
	_safe_disconnect(bus, &"pause_toggled", _on_pause_toggled)


func _safe_disconnect(bus: Node, sig_name: StringName, cb: Callable) -> void:
	if bus.has_signal(sig_name) and bus.is_connected(sig_name, cb):
		bus.disconnect(sig_name, cb)


func _on_level_start_requested(level_number: int) -> void:
	start_level(level_number)


func _on_level_retry_requested() -> void:
	start_level(_current_level_number)


func _on_level_select_requested() -> void:
	var bus: Node = _get_event_bus()
	if bus != null and bus.has_signal(&"plant_food_selected"):
		bus.emit_signal(&"plant_food_selected", false)
	if _hud != null:
		_hud.reset_speed_to_normal()
	else:
		Engine.time_scale = 1.0
	if _almanac != null and _almanac.visible:
		_almanac.close_almanac()
	if _level_select != null:
		_level_select.open_menu(true)


func _on_almanac_open_requested(initial_tab: String, focus_id: String) -> void:
	var bus: Node = _get_event_bus()
	if bus != null and bus.has_signal(&"plant_food_selected"):
		bus.emit_signal(&"plant_food_selected", false)
	if _hud != null:
		_hud.reset_speed_to_normal()
	else:
		Engine.time_scale = 1.0
	if _almanac != null:
		_almanac.open_almanac(initial_tab, focus_id)


func _on_almanac_closed() -> void:
	if _almanac != null:
		_almanac.save_almanac_state()
	# If LevelSelect is still visible behind Almanac, keep simulation paused cleanly.
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			var level_select_open: bool = _level_select != null and _level_select.visible
			if level_select_open:
				tree.paused = true


func _on_level_completed(level_number: int, _unlocked_plants: PackedStringArray) -> void:
	if _hud != null:
		_hud.reset_speed_to_normal()
	else:
		Engine.time_scale = 1.0
	if _lawn != null:
		var touch: TouchInputController = _lawn.get_touch_input()
		if touch != null:
			touch.cancel_pointer()
	if _level_select != null:
		_level_select.mark_level_cleared(level_number)
	if _almanac != null:
		_almanac.save_almanac_state()


func _on_level_failed(_level_number: int, _breached_lane: int) -> void:
	if _hud != null:
		_hud.reset_speed_to_normal()
	else:
		Engine.time_scale = 1.0
	if _lawn != null:
		var touch: TouchInputController = _lawn.get_touch_input()
		if touch != null:
			touch.cancel_pointer()


func _on_pause_toggled(is_paused: bool) -> void:
	if is_paused:
		if _hud != null:
			_hud.reset_speed_to_normal()
		else:
			Engine.time_scale = 1.0
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			var overlay_open: bool = (_almanac != null and _almanac.visible) or (_level_select != null and _level_select.visible)
			tree.paused = is_paused or overlay_open


# ------------------------------------------------------------------------------
# Autoload Helpers
# ------------------------------------------------------------------------------

func _ensure_catalog_loaded() -> void:
	var reg: Node = _get_registry()
	if reg == null:
		return
	var loaded_raw: Variant = reg.call(&"is_loaded")
	if loaded_raw is bool and not (loaded_raw as bool):
		reg.call(&"load_from_json")


func _get_event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus")


func _get_registry() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/FusionRegistry")
