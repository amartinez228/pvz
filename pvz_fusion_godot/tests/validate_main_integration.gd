extends SceneTree

## End-to-end headless integration test for res://scenes/world/main.tscn.
## Verifies full composition of Lawn, HUD, LevelSelect, FusionAlmanac, SfxSynthesizer,
## EventBus level transitions (Levels 1-5), pause/Almanac nesting, speed reset, and clean teardown.

const MAIN_SCENE: PackedScene = preload("res://scenes/world/main.tscn")
const EVENT_BUS_SCRIPT: GDScript = preload("res://scripts/autoload/event_bus.gd")
const REGISTRY_SCRIPT: GDScript = preload("res://scripts/autoload/fusion_registry.gd")

var _ran: bool = false
var _created_bus: Node = null
var _created_reg: Node = null
var _bus: Node = null
var _main_ctrl: MainController = null


func _initialize() -> void:
	print("=== PvZ Fusion Main Scene Integration Validation ===")

	_bus = root.get_node_or_null("EventBus")
	if _bus == null:
		var bus_raw: Variant = EVENT_BUS_SCRIPT.new()
		if bus_raw is Node:
			_created_bus = bus_raw as Node
			_created_bus.name = "EventBus"
			root.add_child(_created_bus)
			_bus = _created_bus

	var reg: Node = root.get_node_or_null("FusionRegistry")
	if reg == null:
		var reg_raw: Variant = REGISTRY_SCRIPT.new()
		if reg_raw is Node:
			_created_reg = reg_raw as Node
			_created_reg.name = "FusionRegistry"
			root.add_child(_created_reg)
			reg = _created_reg

	if _bus == null or reg == null:
		push_error("Failed to bootstrap EventBus or FusionRegistry.")
		quit(1)
		return

	var inst_raw: Variant = MAIN_SCENE.instantiate()
	if not (inst_raw is MainController):
		push_error("main.tscn root is not MainController.")
		quit(1)
		return

	_main_ctrl = inst_raw as MainController
	root.add_child(_main_ctrl)


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true

	var failures: Array[String] = []
	if _main_ctrl == null:
		failures.append("MainController failed to instantiate.")
	else:
		var lawn: LawnController = _main_ctrl.get_lawn()
		var hud: HudController = _main_ctrl.get_hud()
		var almanac: FusionAlmanacController = _main_ctrl.get_almanac()
		var level_select: LevelSelectController = _main_ctrl.get_level_select()
		var sfx: SfxSynthesizer = _main_ctrl.get_sfx()

		# 1. Verify initial Level 1 boot state (after real _ready() lifecycle!)
		if lawn == null or hud == null or almanac == null or level_select == null or sfx == null:
			failures.append("MainController missing one or more required composed child scenes.")
		if _main_ctrl.get_current_level_number() != 1:
			failures.append("Expected initial level 1, got %d." % _main_ctrl.get_current_level_number())
		if lawn != null and lawn.get_sun() != 500:
			failures.append("Expected initial sun 500 on Level 1, got %d." % lawn.get_sun())

		# 2. Switch through all 7 Adventure Levels via EventBus.level_start_requested
		for lv: int in range(1, 8):
			_bus.emit_signal(&"level_start_requested", lv)
			if _main_ctrl.get_current_level_number() != lv:
				failures.append("level_start_requested(%d) did not switch MainController." % lv)
			if lawn != null and lawn.get_current_level_number() != lv:
				failures.append("level_start_requested(%d) did not switch LawnController." % lv)
			if lawn != null and lawn.get_sun() != 500:
				failures.append("Level %d expected starting sun 500." % lv)

		# 3. Verify 2x speed resets when opening Level Select & Almanac, Lawn actually pauses (can_process == false), and nested pause stays intact
		if level_select != null and almanac != null and lawn != null:
			if lawn.process_mode != Node.PROCESS_MODE_PAUSABLE:
				failures.append("Lawn must use PROCESS_MODE_PAUSABLE (1), got %d." % lawn.process_mode)
			if not lawn.can_process():
				failures.append("Lawn should be able to process during active unpaused gameplay.")

			Engine.time_scale = 2.0
			_bus.emit_signal(&"level_select_requested")
			if not is_equal_approx(Engine.time_scale, 1.0):
				failures.append("Opening LevelSelect did not reset Engine.time_scale to 1.0.")
			if not paused:
				failures.append("Opening LevelSelect did not pause SceneTree.")
			if lawn.can_process():
				failures.append("B1 regression: Lawn kept processing (can_process=true) while LevelSelect paused the tree!")
			if not level_select.visible:
				failures.append("LevelSelect did not become visible.")

			# Open Almanac from inside LevelSelect, then close Almanac -> LevelSelect remains open & Lawn stays paused
			_bus.emit_signal(&"almanac_open_requested", "fusions", "")
			if not almanac.visible:
				failures.append("Almanac did not open on almanac_open_requested.")
			if lawn.can_process():
				failures.append("B1 regression: Lawn kept processing while Almanac was open over LevelSelect!")
			almanac.close_almanac()
			if almanac.visible:
				failures.append("Almanac did not close cleanly.")
			if not level_select.visible or not paused or lawn.can_process():
				failures.append("Closing Almanac opened over LevelSelect prematurely unpaused or hid LevelSelect.")

			# Starting a level from LevelSelect dismisses overlays, unpauses, and resumes Lawn processing
			_bus.emit_signal(&"level_start_requested", 1)
			if level_select.visible or paused or not lawn.can_process():
				failures.append("Starting level from LevelSelect did not dismiss menu and resume Lawn.")

			# Standalone Almanac open/close directly from gameplay pauses & resumes Lawn cleanly
			_bus.emit_signal(&"almanac_open_requested", "plants", "peashooter")
			if not almanac.visible or not paused or lawn.can_process():
				failures.append("B1 regression: Opening Almanac from gameplay did not pause Lawn (can_process must be false).")
			almanac.close_almanac()
			if almanac.visible or paused or not lawn.can_process():
				failures.append("Closing standalone Almanac did not resume Lawn processing.")

			# A4 regression: iOS backgrounding pauses Lawn, resets 2x speed, and opens LevelSelect/Pause overlay
			Engine.time_scale = 2.0
			_main_ctrl.handle_application_backgrounded()
			if not paused or lawn.can_process() or not is_equal_approx(Engine.time_scale, 1.0) or not level_select.visible:
				failures.append("A4 regression: iOS backgrounding did not pause Lawn, reset time_scale, and open Pause overlay.")
			level_select.close_menu()
			if paused or not lawn.can_process() or level_select.visible:
				failures.append("A4 regression: Closing Pause overlay after backgrounding did not resume Lawn cleanly.")

		# 4. Retry request restarts current level cleanly + Plant Food initial count & intro skip
		_bus.emit_signal(&"level_start_requested", 3)
		_bus.emit_signal(&"level_retry_requested")
		if _main_ctrl.get_current_level_number() != 3:
			failures.append("level_retry_requested did not reload Level 3.")
		if lawn != null:
			if lawn.get_plant_food() != 1 or lawn.get_max_plant_food() != 4:
				failures.append("Expected starting Plant Food 1/4, got %d/%d." % [lawn.get_plant_food(), lawn.get_max_plant_food()])
			_main_ctrl.set_intro_enabled(true, true)
			_main_ctrl.start_level(1)
			if not lawn.is_intro_active():
				failures.append("Expected level intro active after set_intro_enabled(true, true).")
			_main_ctrl.skip_intro()
			if lawn.is_intro_active() or lawn.get_intro_stage() != "complete":
				failures.append("MainController.skip_intro() did not complete level intro cleanly.")
			_main_ctrl.set_intro_enabled(true, false)

		# 5. Teardown cleanly (zero leaked nodes)
		root.remove_child(_main_ctrl)
		_main_ctrl.free()
		_main_ctrl = null
	BlenderAtlasCache.clear_cache()
	ProceduralIconFactory.clear_cache()

	if _created_reg != null:
		root.remove_child(_created_reg)
		_created_reg.free()
		_created_reg = null
	if _created_bus != null:
		root.remove_child(_created_bus)
		_created_bus.free()
		_created_bus = null

	if failures.is_empty():
		print("[PASS] Main scene composition, Levels 1-5 transitions, overlays, speed reset, and clean teardown verified.")
		print("=== ALL MAIN INTEGRATION CHECKS PASSED ===")
		quit(0)
	else:
		for msg: String in failures:
			push_error("[FAIL] " + msg)
		quit(1)
	return true
