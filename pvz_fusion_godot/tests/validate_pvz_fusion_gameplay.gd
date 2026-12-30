extends SceneTree

## Comprehensive headless Godot 4.3 gameplay verification suite exercising:
## Levels 1-5, tap & drag planting, symmetric fusions + FULL_HEAL + directional
## cherry_explode_1800 + preserve_arm_timer, all Base-5 & 11 fusion behaviors,
## all 8 zombie types/abilities (including cherry_nut_zombie 0.5x cherry dmg),
## lawnmowers, dynamic weighted-HP wave advancement, sun tap/swipe, and shovel.

const LAWN_SCENE: PackedScene = preload("res://scenes/world/lawn.tscn")

var _failures: Array[String] = []
var _checks: int = 0
var _fused_events: Array[Dictionary] = []
var _mower_lanes: Array[int] = []
var _huge_waves: Array[int] = []
var _final_wave_fired: bool = false
var _completed_levels: Array[int] = []
var _failed_levels: Array[Dictionary] = []
var _selection_cleared_count: int = 0
var _intro_stages: Array[String] = []
var _plant_food_events: Array[Dictionary] = []
var _plant_food_activated_ids: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Wait one frame for autoloads (EventBus, FusionRegistry) to initialize cleanly.
	await process_frame

	var bus: Node = root.get_node_or_null("EventBus")
	var reg: Node = root.get_node_or_null("FusionRegistry")
	_check(bus != null, "EventBus autoload must be loaded")
	_check(reg != null, "FusionRegistry autoload must be loaded")
	if bus == null or reg == null:
		_finish()
		return

	_connect_bus_listeners(bus)

	var lawn: LawnController = LAWN_SCENE.instantiate() as LawnController
	_check(lawn != null, "res://scenes/world/lawn.tscn must instantiate as LawnController")
	if lawn == null:
		_finish()
		return
	root.add_child(lawn)
	await process_frame

	_test_levels_1_to_5(lawn)
	_test_tap_and_drag_planting(lawn, bus)
	_test_fusions_and_events(lawn, reg)
	_test_sun_pea_rolling_nut_super_cherry(lawn)
	_test_pea_mine_cherry_mine_sun_bomb_nuts(lawn)
	_test_zombie_abilities(lawn)
	_test_lawnmowers_and_breach(lawn)
	_test_dynamic_wave_advance_and_victory(lawn)
	_test_sun_swipe_shovel_and_fast_forward(lawn)
	_test_regressions_b1_to_b8(lawn, bus)
	_test_pvz2_intro_sun_arc_and_plant_food(lawn, bus)
	_test_new_fusions_expansion(lawn, reg)
	_test_wave_c_chomper_fusions_and_level8(lawn)

	lawn.stop_level()
	lawn.queue_free()
	await process_frame
	await process_frame

	_disconnect_bus_listeners(bus)
	_finish()


func _test_levels_1_to_5(lawn: LawnController) -> void:
	var expected_waves: Array[int] = [10, 10, 10, 20, 20]
	for lvl_num: int in range(1, 6):
		lawn.set_deterministic_mode(true, 100 + lvl_num)
		lawn.start_level(lvl_num)
		_check(lawn.get_current_level_number() == lvl_num, "Level %d must report current_level_number" % lvl_num)
		_check(lawn.get_sun() == 500, "Level %d must start with 500 sun" % lvl_num)
		_check(lawn.get_lawn_grid().rows == 5 and lawn.get_lawn_grid().columns == 9, "Level %d must configure 5x9 grid" % lvl_num)
		_check(lawn.get_lawn_mowers().size() == 5, "Level %d must spawn 5 lane lawnmowers" % lvl_num)
		_check(lawn.get_wave_manager().get_total_waves() == expected_waves[lvl_num - 1],
			"Level %d must have %d waves" % [lvl_num, expected_waves[lvl_num - 1]])


func _test_tap_and_drag_planting(lawn: LawnController, bus: Node) -> void:
	lawn.set_deterministic_mode(true, 200)
	lawn.start_level(1)
	var grid: LawnGrid = lawn.get_lawn_grid()
	var touch: TouchInputController = lawn.get_touch_input()

	# Tap-to-plant Peashooter at (lane=2, col=1)
	bus.emit_signal(&"seed_selected", "peashooter")
	var cell_pos: Vector2 = grid.cell_to_world_center(2, 1)
	touch.begin_pointer(0, cell_pos)
	touch.end_pointer(0, cell_pos, false)
	var p: PlantEntity = lawn.get_plant_at(2, 1)
	_check(p != null and p.plant_data.id == "peashooter", "Tap-to-plant must place peashooter at (2,1)")
	_check(lawn.get_sun() == 400, "Planting peashooter must deduct 100 sun (500 -> 400)")
	_check(lawn.get_seed_cooldown_remaining("peashooter") > 7.0, "Planting peashooter must start 7.5s cooldown")

	# Touch continuous drag-and-drop (pointer_index=0) applies -72px upward lift (and handles Camera2D canvas offset!)
	var canvas_xform: Transform2D = touch.get_global_transform_with_canvas()
	var target_cell_center: Vector2 = grid.cell_to_world_center(1, 3)
	var finger_vp: Vector2 = canvas_xform * (target_cell_center + Vector2(0.0, 72.0))
	bus.emit_signal(&"seed_drag_started", "sunflower", 0, finger_vp)
	bus.emit_signal(&"seed_drag_moved", "sunflower", 0, finger_vp)
	bus.emit_signal(&"seed_drag_ended", "sunflower", 0, finger_vp, false)
	var sf: PlantEntity = lawn.get_plant_at(1, 3)
	_check(sf != null and sf.plant_data.id == "sunflower", "Touch seed drag must apply -72px upward lift and place sunflower at (1,3)")
	_check(lawn.get_sun() == 350, "Planting sunflower must deduct 50 sun (400 -> 350)")

	# Cancelled drag must not plant or deduct sun
	var cancel_vp: Vector2 = canvas_xform * grid.cell_to_world_center(0, 0)
	bus.emit_signal(&"seed_drag_started", "wall_nut", -1, cancel_vp)
	bus.emit_signal(&"seed_drag_ended", "wall_nut", -1, cancel_vp, true)
	_check(lawn.get_plant_at(0, 0) == null and lawn.get_sun() == 350, "Cancelled drag must not plant or spend sun")

	# Mouse drag (pointer_index=-1) lands cleanly with 0 lift
	bus.emit_signal(&"seed_drag_started", "wall_nut", -1, cancel_vp)
	bus.emit_signal(&"seed_drag_ended", "wall_nut", -1, cancel_vp, false)
	var wn: PlantEntity = lawn.get_plant_at(0, 0)
	_check(wn != null and wn.plant_data.id == "wall_nut", "Mouse drag must place wall_nut directly under cursor at (0,0)")


func _test_fusions_and_events(lawn: LawnController, reg: Node) -> void:
	lawn.set_deterministic_mode(true, 300)
	lawn.start_level(2)
	lawn.add_sun(5000)
	_fused_events.clear()

	# 1. Symmetric Peashooter + Sunflower -> Sun-Pea + FULL_HEAL
	var r1: Dictionary = lawn.try_place_or_fuse(0, 1, "peashooter")
	var r1_ok: bool = (r1.get("ok", false) == true)
	_check(r1_ok, "Place peashooter for fusion test")
	var base_p: PlantEntity = lawn.get_plant_at(0, 1)
	lawn.get_lane_simulator().apply_damage(base_p.entity_id, 220.0, "bite")
	base_p.sync_hp(80.0)
	var f1: Dictionary = lawn.try_place_or_fuse(0, 1, "sunflower")
	var sun_pea: PlantEntity = lawn.get_plant_at(0, 1)
	_check(str(f1.get("action", "")) == "fused" and sun_pea != null and sun_pea.plant_data.id == "pea_sunflower",
		"Peashooter + Sunflower must fuse into pea_sunflower")
	_check(is_equal_approx(sun_pea.current_hp, 300.0), "Fusion FULL_HEAL must restore damaged base plant to 300 HP")
	var disc_sp: bool = (reg.call(&"is_fusion_discovered", "recipe_pea_sunflower") == true)
	_check(disc_sp, "Fusion must mark recipe discovered in Almanac")
	_check(_fused_events.size() == 1, "EventBus.plant_fused must fire on fusion")

	# 2. Directional cherry_explode_1800 (cherry_bomb placed as catalyst -> fires 1800 blast)
	lawn.start_level(2)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(2, 3, "peashooter")
	var z_near: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 2, 4.0, 1)
	var f_cherry: Dictionary = lawn.try_place_or_fuse(2, 3, "cherry_bomb")
	var c_shooter: PlantEntity = lawn.get_plant_at(2, 3)
	_check(str(f_cherry.get("action", "")) == "fused" and c_shooter != null and c_shooter.plant_data.id == "cherry_shooter",
		"Peashooter + Cherry Bomb must fuse into cherry_shooter")
	var cherry_fired: bool = (f_cherry.get("cherry_blast_triggered", false) == true)
	_check(cherry_fired and z_near.is_dead,
		"Placing cherry_bomb as catalyst must trigger directional cherry_explode_1800 killing nearby zombies")

	# Reverse order (peashooter onto cherry_bomb mid-fuse) must NOT fire immediate cherry_explode_1800
	lawn.start_level(2)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(2, 3, "cherry_bomb")
	var z_safe: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 2, 4.0, 1)
	var f_rev: Dictionary = lawn.try_place_or_fuse(2, 3, "peashooter")
	var rev_fired: bool = (f_rev.get("cherry_blast_triggered", false) == true)
	_check(str(f_rev.get("action", "")) == "fused" and not rev_fired and not z_safe.is_dead,
		"Placing peashooter onto cherry_bomb must NOT fire directional cherry_explode_1800")

	# 3. preserve_arm_timer (potato_mine + sunflower -> sun_mine preserves remaining arm timer >= 0.5s)
	lawn.start_level(1)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(1, 2, "potato_mine")
	lawn.step_simulation(10.0) # ~5.83s remaining on arm timer
	var f_mine: Dictionary = lawn.try_place_or_fuse(1, 2, "sunflower")
	var sun_mine: PlantEntity = lawn.get_plant_at(1, 2)
	_check(str(f_mine.get("action", "")) == "fused" and sun_mine != null and sun_mine.plant_data.id == "sun_mine",
		"Potato Mine + Sunflower must fuse into sun_mine")
	var mine_b: PlantArmedLandmineBehavior = sun_mine.get_behavior_by_id("armed_landmine") as PlantArmedLandmineBehavior
	_check(mine_b != null and not mine_b.is_armed() and mine_b.get_remaining_arm_time() < 8.0 and mine_b.get_remaining_arm_time() >= 0.5,
		"Sun-Mine must preserve Potato Mine remaining arm timer clamped >= 0.5s")
	_check(lawn.get_active_sun_orbs().size() >= 1, "Sun-Mine sun_on_spawn must drop +25 sun orb")

	# Clamp >= 0.5s even when base potato mine is already armed (0.0s remaining)
	lawn.start_level(1)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(1, 2, "potato_mine")
	lawn.step_simulation(17.0)
	lawn.try_place_or_fuse(1, 2, "sunflower")
	var sm2: PlantEntity = lawn.get_plant_at(1, 2)
	var mb2: PlantArmedLandmineBehavior = sm2.get_behavior_by_id("armed_landmine") as PlantArmedLandmineBehavior
	_check(mb2 != null and not mb2.is_armed() and mb2.get_remaining_arm_time() >= 0.5,
		"preserve_arm_timer must clamp transferred timer to >= 0.5s")


func _test_sun_pea_rolling_nut_super_cherry(lawn: LawnController) -> void:
	# 1. Sun-Pea 3rd-hit sun orb drop
	lawn.set_deterministic_mode(true, 400)
	lawn.start_level(1)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(0, 1, "peashooter")
	lawn.try_place_or_fuse(0, 1, "sunflower")
	var z_sponge: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 0, 5.0, 1)
	var orbs_before: int = lawn.get_active_sun_orbs().size()
	# Simulate ~5.5s so Sun-Pea fires >= 3 small_sun_pea hits (note: Sunflower produce_sun initial_delay is 5.5s, check at 4.8s!)
	lawn.step_simulation(4.8)
	var sun_five_found: bool = false
	for orb: SunOrb in lawn.get_active_sun_orbs():
		if orb.amount == 5:
			sun_five_found = true
			break
	_check(sun_five_found and lawn.get_active_sun_orbs().size() > orbs_before and not z_sponge.is_dead,
		"Sun-Pea must drop a +5 sun orb on every 3rd small_sun_pea hit")

	# 2. Pea-Nut infinite-piercing rolling_nut
	lawn.start_level(1)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(1, 1, "peashooter")
	lawn.try_place_or_fuse(1, 1, "wall_nut")
	var p_nut: PlantEntity = lawn.get_plant_at(1, 1)
	_check(p_nut != null and p_nut.plant_data.id == "pea_nut" and is_equal_approx(p_nut.max_hp, 4000.0),
		"Peashooter + Wall-nut must fuse into 4000 HP pea_nut")
	var z1: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 1, 3.5, 1)
	var z2: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 1, 4.5, 1)
	var z3: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 1, 5.5, 1)
	lawn.step_simulation(3.5)
	_check(z1.current_hp < 270.0 and z2.current_hp < 270.0 and z3.current_hp < 270.0,
		"Pea-Nut rolling_nut must pierce through all 3 lined-up zombies")

	# 3. Tier-2 Super Cherry Shooter single-hit 300 dmg explode_on_hit (NEVER double-counted!)
	lawn.start_level(2)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(2, 1, "peashooter")
	lawn.try_place_or_fuse(2, 1, "cherry_bomb")
	# Reset cherry_bomb cooldown cleanly by advancing time on empty board (keep level clean via restart helper)
	lawn._seed_cooldowns["cherry_bomb"] = 0.0
	var f_super: Dictionary = lawn.try_place_or_fuse(2, 1, "cherry_bomb")
	var super_c: PlantEntity = lawn.get_plant_at(2, 1)
	_check(str(f_super.get("action", "")) == "fused" and super_c != null and super_c.plant_data.id == "super_cherry_shooter",
		"Cherry-Pea + Cherry Bomb must fuse into Tier-2 super_cherry_shooter")
	var zb_primary: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 2, 4.5, 1) # 1100 armor + 270 hp = 1370
	var zb_adj: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 3, 4.4, 1)
	lawn.step_simulation(1.6) # First shot hits around ~1.2s; second shot won't fire until 3.0s later
	_check(is_equal_approx(zb_primary.armor_hp, 800.0),
		"super_cherry_bomb must deal EXACTLY 300 dmg (not 600 double-counted) to primary target; got armor=%.1f" % zb_primary.armor_hp)
	_check(is_equal_approx(zb_adj.armor_hp, 800.0),
		"super_cherry_bomb must deal 300 splash dmg to adjacent-lane target within 1.0 cell; got armor=%.1f" % zb_adj.armor_hp)


func _test_pea_mine_cherry_mine_sun_bomb_nuts(lawn: LawnController) -> void:
	# 1. Sun-Bomb: no fuse blast on creation; 1.0s fuse blasts 3x3 and grants +25 sun per zombie hit
	lawn.set_deterministic_mode(true, 500)
	lawn.start_level(1)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(2, 4, "sunflower")
	var sb_z1: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 1, 4.5, 1)
	var sb_z2: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 2, 4.8, 1)
	var sb_z3: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 3, 4.3, 1)
	var f_sb: Dictionary = lawn.try_place_or_fuse(2, 4, "cherry_bomb")
	var sb_fired: bool = (f_sb.get("cherry_blast_triggered", false) == true)
	_check(str(f_sb.get("action", "")) == "fused" and not sb_fired,
		"Sun-Bomb fusion must skip immediate cherry_explode_1800")
	_check(not sb_z1.is_dead and not sb_z2.is_dead and not sb_z3.is_dead,
		"Sun-Bomb targets must survive until 1.0s fuse completes")
	lawn.step_simulation(1.2)
	_check(sb_z1.is_dead and sb_z2.is_dead and sb_z3.is_dead, "Sun-Bomb must kill all 3 zombies in 3x3 after 1.0s fuse")
	var sb_sun_total: int = 0
	for orb: SunOrb in lawn.get_active_sun_orbs():
		sb_sun_total += orb.amount
	_check(sb_sun_total == 75, "Sun-Bomb hitting 3 zombies must spawn exactly 75 sun (got %d)" % sb_sun_total)

	# 2. Cherry-Nut: cherry_heal (+200 HP & cherry immune) + explode_on_death (combat only, not shovel!)
	lawn.start_level(1)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(2, 3, "wall_nut")
	lawn.try_place_or_fuse(2, 3, "cherry_bomb")
	var c_nut: PlantEntity = lawn.get_plant_at(2, 3)
	_check(c_nut != null and c_nut.plant_data.id == "cherry_nut", "Wall-nut + Cherry Bomb must fuse into cherry_nut")
	lawn._handle_apply_direct_damage(c_nut.entity_id, 500.0, "bite", -1, false, false)
	_check(is_equal_approx(c_nut.current_hp, 3500.0), "Cherry-Nut must take normal bite damage (4000 -> 3500)")
	lawn._seed_cooldowns["cherry_bomb"] = 0.0
	lawn.try_place_or_fuse(2, 4, "cherry_bomb")
	lawn.step_simulation(1.2) # Neighboring Cherry Bomb explodes
	_check(is_equal_approx(c_nut.current_hp, 3700.0),
		"Cherry-Nut must ignore cherry blast damage and heal +200 HP (3500 -> 3700, got %.1f)" % c_nut.current_hp)
	# Kill Cherry-Nut in combat -> must trigger 1800 death blast
	var z_cn: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 2, 4.0, 1)
	lawn._handle_apply_direct_damage(c_nut.entity_id, 9999.0, "bite", -1, false, false)
	_check(c_nut.is_dead and z_cn.is_dead, "Cherry-Nut combat death must trigger 1800 3x3 explosion")

	# Shoveling a Cherry-Nut must NEVER trigger death explosion!
	lawn._seed_cooldowns["wall_nut"] = 0.0
	lawn._seed_cooldowns["cherry_bomb"] = 0.0
	lawn.try_place_or_fuse(1, 3, "wall_nut")
	lawn.try_place_or_fuse(1, 3, "cherry_bomb")
	var z_shov: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 1, 4.0, 1)
	_check(lawn.try_shovel(1, 3), "Shovel must remove cherry_nut")
	_check(not z_shov.is_dead, "Shoveling Cherry-Nut must NOT trigger explode_on_death")

	# 3. Potato-Nut stage blasts (500 dmg at 2/3 & 1/3 HP)
	lawn.start_level(1)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(2, 3, "wall_nut")
	lawn.try_place_or_fuse(2, 3, "potato_mine")
	var pot_nut: PlantEntity = lawn.get_plant_at(2, 3)
	_check(pot_nut != null and pot_nut.plant_data.id == "potato_nut", "Wall-nut + Potato Mine must fuse into potato_nut")
	var z_pn: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 2, 4.0, 1) # 1100 armor
	lawn._handle_apply_direct_damage(pot_nut.entity_id, 1400.0, "bite", -1, false, false) # 4000 -> 2600 (< 2/3)
	_check(is_equal_approx(z_pn.armor_hp, 600.0),
		"Potato-Nut crossing 2/3 HP must blast nearby zombie for 500 dmg (got armor=%.1f)" % z_pn.armor_hp)

	# 4. Pea-Mine: +50 spawn refund, dynamic attack rate, 36-pea radial burst on death
	lawn.start_level(1)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(2, 4, "peashooter")
	lawn.try_place_or_fuse(2, 4, "potato_mine")
	var pea_mine: PlantEntity = lawn.get_plant_at(2, 4)
	_check(pea_mine != null and pea_mine.plant_data.id == "pea_mine", "Peashooter + Potato Mine must fuse into pea_mine")
	var found_50: bool = false
	for orb: SunOrb in lawn.get_active_sun_orbs():
		if orb.amount == 50:
			found_50 = true
	_check(found_50, "Pea-Mine sun_on_spawn must spawn +50 sun orb")
	var z_close: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 2, 5.1, 1) # ~0.6 cells away
	_check(pea_mine.get_effective_attack_rate() < 0.7,
		"Pea-Mine dynamic_attack_rate must accelerate near 0.5s when zombie is close (got %.2f)" % pea_mine.get_effective_attack_rate())
	var z_top_lane: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 0, 4.5, 1)
	lawn._handle_apply_direct_damage(pea_mine.entity_id, 500.0, "bite", -1, false, false)
	_check(z_close.is_dead, "Pea-Mine combat death must detonate for 1800 dmg")
	_check(lawn.get_active_projectiles().size() == 36,
		"Pea-Mine combat death must spawn 36 radial potato_pea projectiles (got %d)" % lawn.get_active_projectiles().size())
	lawn.step_simulation(0.8)
	_check(z_top_lane.current_hp < 270.0, "Pea-Mine 36-pea radial burst must hit zombies across other lanes")

	# 5. Cherry-Mine: immediately armed, spawns 5.0s Potato Mines in 3x3 on detonation
	lawn.start_level(1)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(2, 4, "potato_mine")
	lawn.try_place_or_fuse(2, 4, "cherry_bomb")
	var c_mine: PlantEntity = lawn.get_plant_at(2, 4)
	_check(c_mine != null and c_mine.plant_data.id == "cherry_mine", "Potato Mine + Cherry Bomb must fuse into cherry_mine")
	var cm_b: PlantArmedLandmineBehavior = c_mine.get_behavior_by_id("armed_landmine") as PlantArmedLandmineBehavior
	_check(cm_b != null and cm_b.is_armed(), "Cherry-Mine must start immediately armed")
	var z_cm: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 2, 4.8, 1)
	lawn.step_simulation(0.1)
	_check(z_cm.is_dead, "Cherry-Mine must immediately detonate on approaching zombie")
	var spawned_mines: int = 0
	for r: int in range(1, 4):
		for c: int in range(3, 6):
			var mp: PlantEntity = lawn.get_plant_at(r, c)
			if mp != null and mp.plant_data.id == "potato_mine":
				spawned_mines += 1
	_check(spawned_mines == 9, "Cherry-Mine must plant 5.0s Potato Mines across all 9 empty 3x3 tiles (got %d)" % spawned_mines)

	# 6. Sun-Nut: damage-stage +25 sun, combat death +50 sun, shovel NO death sun
	lawn.start_level(1)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(0, 2, "sunflower")
	lawn.try_place_or_fuse(0, 2, "wall_nut")
	var sun_nut: PlantEntity = lawn.get_plant_at(0, 2)
	_check(sun_nut != null and sun_nut.plant_data.id == "sun_nut" and is_equal_approx(sun_nut.max_hp, 4000.0),
		"Sunflower + Wall-nut must fuse into 4000 HP sun_nut")
	var orbs_sn0: int = lawn.get_active_sun_orbs().size()
	lawn._handle_apply_direct_damage(sun_nut.entity_id, 1400.0, "bite", -1, false, false) # < 2/3 HP -> +25 sun
	_check(lawn.get_active_sun_orbs().size() == orbs_sn0 + 1, "Sun-Nut crossing 2/3 HP must drop +25 sun orb")
	lawn._handle_apply_direct_damage(sun_nut.entity_id, 3000.0, "bite", -1, false, false) # Combat death -> +25 (1/3) +50 (death)
	var found_sn_death_50: bool = false
	for orb: SunOrb in lawn.get_active_sun_orbs():
		if orb.amount == 50:
			found_sn_death_50 = true
	_check(sun_nut.is_dead and found_sn_death_50, "Sun-Nut combat death must drop +50 sun orb")
	lawn._seed_cooldowns["sunflower"] = 0.0
	lawn._seed_cooldowns["wall_nut"] = 0.0
	lawn.try_place_or_fuse(0, 4, "sunflower")
	lawn.try_place_or_fuse(0, 4, "wall_nut")
	var orbs_before_shov: int = lawn.get_active_sun_orbs().size()
	_check(lawn.try_shovel(0, 4), "Shovel must remove sun_nut")
	_check(lawn.get_active_sun_orbs().size() == orbs_before_shov, "Shoveling Sun-Nut must NOT trigger sun_on_death")


func _test_zombie_abilities(lawn: LawnController) -> void:
	# 1. Authoritative eat_plant timing ([0.3333, 1.1] per 1.35s, 50 dmg per bite)
	lawn.set_deterministic_mode(true, 600)
	lawn.start_level(1)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(0, 3, "sunflower")
	var sf: PlantEntity = lawn.get_plant_at(0, 3)
	var z_eat: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 0, 4.05, 1) # Right against plant hitbox (3.5 + 0.28 + 0.26 = 4.04)
	lawn.step_simulation(0.45)
	_check(is_equal_approx(sf.current_hp, 250.0), "First bite at 0.3333s must deal 50 dmg (300 -> 250, got %.1f)" % sf.current_hp)
	lawn.step_simulation(0.80) # Total 1.25s -> past second bite at 1.1s
	_check(is_equal_approx(sf.current_hp, 200.0), "Second bite at 1.10s must deal 50 dmg (250 -> 200, got %.1f)" % sf.current_hp)
	_check(not z_eat.is_dead, "Eating zombie stays alive")

	# 2. Pole Vaulting Zombie: vaults over first plant over 1.75s then slows x0.2612
	lawn.start_level(4)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(2, 5, "wall_nut")
	var wn: PlantEntity = lawn.get_plant_at(2, 5)
	var pv: ZombieEntity = lawn.spawn_zombie_direct("polevaulter_zombie", 2, 6.2, 1)
	var sprint_speed: float = pv.get_effective_move_speed()
	lawn.step_simulation(2.5)
	_check(pv.pos_cell.x < wn.pos_cell.x - 0.3, "Polevaulter must vault cleanly behind the Wall-nut (pv.x=%.2f, wn.x=%.2f)" % [pv.pos_cell.x, wn.pos_cell.x])
	_check(is_equal_approx(wn.current_hp, 4000.0), "Polevaulter must not eat the plant it vaulted over")
	_check(pv.get_effective_move_speed() < sprint_speed * 0.35, "Polevaulter must slow down by x0.2612 after vaulting")

	# 3. Hybrid Peashooter Zombie: fires leftward zombie_pea damaging plants
	lawn.start_level(5)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(1, 2, "wall_nut")
	var target_wn: PlantEntity = lawn.get_plant_at(1, 2)
	var pz: ZombieEntity = lawn.spawn_zombie_direct("peashooter_zombie", 1, 7.0, 1)
	lawn.step_simulation(2.5)
	_check(not pz.is_dead and target_wn.current_hp < 4000.0,
		"Peashooter Zombie must fire leftward zombie_pea damaging plants (wn hp=%.1f)" % target_wn.current_hp)

	# 4. Hybrid Cherry-Nut Zombie: armor_absorb.cherry_damage_mult = 0.5 halves cherry damage!
	lawn.start_level(5)
	lawn.add_sun(5000)
	var cnz: ZombieEntity = lawn.spawn_zombie_direct("cherry_nut_zombie", 2, 4.2, 1) # 1100 armor + 270 hp
	lawn.try_place_or_fuse(2, 4, "cherry_bomb")
	lawn.step_simulation(1.2)
	_check(not cnz.is_dead and is_equal_approx(cnz.armor_hp, 200.0) and is_equal_approx(cnz.current_hp, 270.0),
		"Cherry-Nut Zombie (0.5x cherry dmg) must take 900 dmg from 1800 Cherry Bomb (armor 1100->200, hp=270; got armor=%.1f hp=%.1f)" % [cnz.armor_hp, cnz.current_hp])

	# 5. Hybrid Wall-nut Zombie: 270 body + 1100 armor1 absorbs damage cleanly before body
	var wnz: ZombieEntity = lawn.spawn_zombie_direct("wall_nut_zombie", 0, 6.0, 1)
	_check(wnz != null and is_equal_approx(wnz.max_armor_hp, 1100.0) and is_equal_approx(wnz.max_hp, 270.0),
		"Wall-nut Zombie must initialize with 270 body HP + 1100 armor HP")
	lawn._handle_apply_direct_damage(wnz.entity_id, 1200.0, "normal", -1, false, false)
	_check(not wnz.is_dead and is_equal_approx(wnz.armor_hp, 0.0) and is_equal_approx(wnz.current_hp, 170.0),
		"Wall-nut Zombie armor overflow must leave 170 body HP")


func _test_lawnmowers_and_breach(lawn: LawnController) -> void:
	lawn.set_deterministic_mode(true, 700)
	lawn.start_level(1)
	_mower_lanes.clear()
	_failed_levels.clear()

	# First breach on lane 3 triggers lawnmower and wipes multiple zombies in lane 3
	var zm1: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 3, -0.25, 1)
	var zm2: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 3, 4.0, 1)
	lawn.step_simulation(2.5)
	_check(_mower_lanes.has(3), "First zombie reaching MOWER_X_CELL must emit lane_mower_triggered(3)")
	_check(zm1.is_dead and zm2.is_dead, "Triggered lawnmower must crush all zombies in its lane")
	_check(lawn.get_lawn_mowers()[3].is_spent(), "Lawnmower must transition to SPENT after clearing lane")
	_check(_failed_levels.is_empty(), "First breach protected by lawnmower must NOT fail level")

	# Second breach on spent lane 3 triggers level_failed
	lawn.spawn_zombie_direct("normal_zombie", 3, -1.0, 1)
	lawn.step_simulation(2.0)
	var fail_lane_match: bool = false
	if _failed_levels.size() == 1:
		var lane_raw: Variant = _failed_levels[0].get("lane", -1)
		fail_lane_match = (lane_raw is int and lane_raw == 3)
	_check(fail_lane_match,
		"Second breach in a spent lane must trigger level_failed(1, 3)")


func _test_dynamic_wave_advance_and_victory(lawn: LawnController) -> void:
	lawn.set_deterministic_mode(true, 800)
	lawn.start_level(1)
	_huge_waves.clear()
	_final_wave_fired = false
	_completed_levels.clear()

	# Advance past first_wave_delay (15.0s) so Wave 1 activates and spawns 1 normal zombie
	lawn.step_simulation(15.2)
	_check(lawn.get_current_wave_index() == 1, "Wave 1 must activate after 15.0s first_wave_delay")
	_check(lawn.get_active_zombies().size() == 1, "Wave 1 must spawn 1 zombie")

	# Kill Wave 1 zombie after 4.3s (> wave_min_interval 4.2s) -> remaining timer clamped to <= 1.8s
	lawn.step_simulation(4.3)
	for z: ZombieEntity in lawn.get_active_zombies():
		lawn._handle_apply_direct_damage(z.entity_id, 9999.0, "normal", -1, true, false)
	lawn.step_simulation(0.1)
	_check(lawn.get_wave_manager().get_remaining_wave_time() <= 1.85,
		"Clearing wave HP after 4.2s must clamp remaining wave timer to 1.8s (got %.2f)" % lawn.get_wave_manager().get_remaining_wave_time())

	# Step through to Wave 9 (pre-huge wave with hp_advance_threshold = 0.0)
	var safety: int = 0
	while lawn.get_current_wave_index() < 9 and safety < 200:
		safety += 1
		lawn.step_simulation(1.0)
		for z: ZombieEntity in lawn.get_active_zombies():
			lawn._handle_apply_direct_damage(z.entity_id, 9999.0, "normal", -1, true, false)
	_check(lawn.get_current_wave_index() == 9, "Must reach pre-huge Wave 9 cleanly")

	# On Wave 9, spawn all 15 zombies (~4.5s) and leave 1 alive -> must NOT early-advance at 5.0s
	lawn.step_simulation(5.0)
	var w9_zombies: Array[ZombieEntity] = lawn.get_active_zombies()
	for i: int in range(w9_zombies.size() - 1):
		lawn._handle_apply_direct_damage(w9_zombies[i].entity_id, 9999.0, "normal", -1, true, false)
	lawn.step_simulation(0.2)
	_check(lawn.get_wave_manager().get_remaining_wave_time() > 10.0,
		"Wave 9 (hp_advance_threshold=0.0) must NOT early-advance while 1 zombie survives")

	# Kill the last Wave 9 zombie -> triggers IMMEDIATE advance (0.0s extra delay, B3) to Flag Wave 10!
	for z: ZombieEntity in lawn.get_active_zombies():
		lawn._handle_apply_direct_damage(z.entity_id, 9999.0, "normal", -1, true, false)
	lawn.step_simulation(0.08)
	_check(lawn.get_current_wave_index() == 10, "Killing 100% of Wave 9 must immediately advance to Flag Wave 10 without 1.8s delay")
	_check(_huge_waves.has(10), "Flag Wave 10 must emit huge_wave_approaching(10)")

	# Final wave must NOT win while pending/active zombies remain; wins immediately when all die!
	lawn.step_simulation(6.0) # Past 5.0s flag_wave_delay so Flag Zombie & wave 10 zombies begin spawning
	_check(_final_wave_fired, "Final wave must emit final_wave_approaching()")
	_check(_completed_levels.is_empty(), "Level must NOT complete while final-wave zombies remain")
	# Spawn remaining wave 10 zombies and clear all of them
	for _step: int in range(15):
		lawn.step_simulation(1.0)
		for z: ZombieEntity in lawn.get_active_zombies():
			lawn._handle_apply_direct_damage(z.entity_id, 9999.0, "normal", -1, true, false)
	_check(_completed_levels.has(1), "Level 1 must emit level_completed once all final-wave zombies are dead")


func _test_sun_swipe_shovel_and_fast_forward(lawn: LawnController) -> void:
	lawn.set_deterministic_mode(true, 900)
	lawn.start_level(1)
	var grid: LawnGrid = lawn.get_lawn_grid()
	var touch: TouchInputController = lawn.get_touch_input()

	# Spawn 3 sun orbs in a horizontal row and swipe across them in one drag!
	var p0: Vector2 = grid.cell_to_world_center(2, 2)
	var p1: Vector2 = grid.cell_to_world_center(2, 3)
	var p2: Vector2 = grid.cell_to_world_center(2, 4)
	lawn._handle_spawn_sun(25, p0, false)
	lawn._handle_spawn_sun(25, p1, false)
	lawn._handle_spawn_sun(25, p2, false)
	var sun_before: int = lawn.get_sun()
	touch.begin_pointer(0, p0 + Vector2(30.0, 0.0)) # Within 84px generous radius
	touch.move_pointer(0, p1)
	touch.move_pointer(0, p2)
	touch.end_pointer(0, p2, false)
	_check(lawn.get_sun() == sun_before + 75,
		"Single swipe across 3 sun orbs must collect all +75 sun (got +%d)" % (lawn.get_sun() - sun_before))

	# Test 2x speed simulation stepping cleanly (Engine.time_scale = 2.0 restored cleanly)
	Engine.time_scale = 2.0
	lawn.step_simulation(LaneSimulator.FIXED_STEP * 2.0 * 30.0)
	Engine.time_scale = 1.0
	_check(not lawn.is_level_ended(), "2x fast-forward simulation stepping runs cleanly")


func _test_regressions_b1_to_b8(lawn: LawnController, bus: Node) -> void:
	# B1: Lawn must be PROCESS_MODE_PAUSABLE and ignore gameplay events while paused
	lawn.set_deterministic_mode(true, 950)
	lawn.start_level(1)
	_check(lawn.process_mode == Node.PROCESS_MODE_PAUSABLE, "B1: Lawn root must use PROCESS_MODE_PAUSABLE")
	paused = true
	_check(not lawn.can_process(), "B1: Lawn must stop processing when SceneTree is paused")
	var t_before: float = lawn._sim_time
	lawn._physics_process(0.5)
	_check(is_equal_approx(lawn._sim_time, t_before), "B1: _physics_process must not advance simulation while paused")
	bus.emit_signal(&"seed_selected", "peashooter")
	bus.emit_signal(&"shovel_toggled", true)
	_check(lawn._selected_seed_id.is_empty() and not lawn._shovel_active,
		"B1: Paused Lawn must ignore seed_selected and shovel_toggled EventBus actions")
	paused = false

	# B2: preserve_arm_timer must NOT double-count the 0.8333s rise animation
	lawn.start_level(1)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(1, 2, "potato_mine")
	lawn.step_simulation(10.0) # Remaining total time should be 5.8333s (5.0s buried + 0.8333s rise)
	var before_rem: float = (lawn.get_plant_at(1, 2).get_behavior_by_id("armed_landmine") as PlantArmedLandmineBehavior).get_remaining_arm_time()
	lawn.try_place_or_fuse(1, 2, "sunflower")
	var sm_b2: PlantEntity = lawn.get_plant_at(1, 2)
	var mb_b2: PlantArmedLandmineBehavior = sm_b2.get_behavior_by_id("armed_landmine") as PlantArmedLandmineBehavior
	_check(absf(mb_b2.get_remaining_arm_time() - before_rem) < 0.05,
		"B2: Sun-Mine must preserve exact total arm time without double-counting rise (before=%.2f after=%.2f)" % [before_rem, mb_b2.get_remaining_arm_time()])
	lawn.step_simulation(before_rem + 0.05)
	_check(mb_b2.is_armed(), "B2: Sun-Mine must become armed right after preserved total time (no extra 0.8333s delay)")

	# B2 (<= 0.5s clamp enters rising state directly, arms in exactly 0.5s, NOT 1.3333s)
	lawn.start_level(1)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(1, 2, "potato_mine")
	lawn.step_simulation(17.0) # Already armed (0.0s remaining)
	lawn.try_place_or_fuse(1, 2, "sunflower")
	var mb_clamp: PlantArmedLandmineBehavior = lawn.get_plant_at(1, 2).get_behavior_by_id("armed_landmine") as PlantArmedLandmineBehavior
	_check(absf(mb_clamp.get_remaining_arm_time() - 0.5) < 0.02,
		"B2: Clamped preserve_arm_timer must equal 0.5s total, not 1.3333s (got %.3f)" % mb_clamp.get_remaining_arm_time())
	lawn.step_simulation(0.55)
	_check(mb_clamp.is_armed(), "B2: Clamped 0.5s Sun-Mine must arm within 0.55s")

	# B4: Polevaulter must NOT skip two adjacent plants
	lawn.start_level(4)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(2, 4, "wall_nut")
	lawn._seed_cooldowns["wall_nut"] = 0.0
	lawn.try_place_or_fuse(2, 3, "wall_nut")
	var front_nut: PlantEntity = lawn.get_plant_at(2, 4)
	var rear_nut: PlantEntity = lawn.get_plant_at(2, 3)
	var pv2: ZombieEntity = lawn.spawn_zombie_direct("polevaulter_zombie", 2, 5.2, 1)
	lawn.step_simulation(3.5)
	_check(pv2.pos_cell.x > rear_nut.pos_cell.x and pv2.pos_cell.x < front_nut.pos_cell.x,
		"B4: Polevaulter must land between front col 4 and rear col 3 (pv.x=%.2f)" % pv2.pos_cell.x)
	_check(is_equal_approx(front_nut.current_hp, 4000.0) and rear_nut.current_hp < 4000.0,
		"B4: Polevaulter must vault front plant and stop to eat second adjacent plant (rear hp=%.1f)" % rear_nut.current_hp)

	# B5 & B6: Progression enforcement (unlocked_plants & recipe.unlock_level) + atomic zero-cost rejection
	lawn.start_level(1)
	lawn.add_sun(5000)
	var sun_b6: int = lawn.get_sun()
	var locked_plant_res: Dictionary = lawn.try_place_or_fuse(0, 0, "pea_sunflower")
	var locked_plant_ok: bool = (locked_plant_res.get("ok", false) == true)
	_check(not locked_plant_ok and str(locked_plant_res.get("reason", "")) == "plant_locked" and lawn.get_sun() == sun_b6,
		"B6/B5: Direct placement of non-unlocked hybrid plant must fail atomically with reason=plant_locked")
	lawn.try_place_or_fuse(2, 2, "peashooter")
	lawn.try_place_or_fuse(2, 2, "cherry_bomb") # -> cherry_shooter (unlock_level=1, allowed on Lv1)
	lawn._seed_cooldowns["cherry_bomb"] = 0.0
	var sun_before_t2: int = lawn.get_sun()
	var locked_t2_res: Dictionary = lawn.try_place_or_fuse(2, 2, "cherry_bomb") # super_cherry_shooter unlock_level=2!
	var locked_t2_ok: bool = (locked_t2_res.get("ok", false) == true)
	_check(not locked_t2_ok and str(locked_t2_res.get("reason", "")) == "recipe_locked" and lawn.get_sun() == sun_before_t2 and lawn.get_seed_cooldown_remaining("cherry_bomb") == 0.0,
		"B6/B5: Tier-2 super_cherry_shooter (unlock_level=2) must be locked on Level 1 without spending sun or cooldown")

	# B7 & B8: Multi-touch drag protection, drag emits seed_selection_cleared, cancelled sun swipe does NOT collect
	lawn.start_level(1)
	lawn.add_sun(1000)
	var grid: LawnGrid = lawn.get_lawn_grid()
	var touch: TouchInputController = lawn.get_touch_input()
	var xform: Transform2D = touch.get_global_transform_with_canvas()
	_selection_cleared_count = 0
	bus.emit_signal(&"seed_selected", "wall_nut")
	var drop_vp: Vector2 = xform * (grid.cell_to_world_center(0, 5) + Vector2(0.0, 72.0))
	bus.emit_signal(&"seed_drag_started", "peashooter", 0, drop_vp)
	_check(_selection_cleared_count >= 1, "B8: Starting seed drag must emit seed_selection_cleared when clearing selected seed")
	# Second finger drag must NOT overwrite active drag!
	bus.emit_signal(&"seed_drag_started", "sunflower", 1, drop_vp)
	bus.emit_signal(&"seed_drag_ended", "sunflower", 1, drop_vp, false)
	_check(lawn.get_plant_at(0, 5) == null, "B7: Secondary pointer drag must not overwrite or end primary active drag")
	# Even if mismatched plant_id is passed on end, LawnController must use stored _drag_plant_id ("peashooter")
	bus.emit_signal(&"seed_drag_ended", "sunflower", 0, drop_vp, false)
	var placed_b7: PlantEntity = lawn.get_plant_at(0, 5)
	_check(placed_b7 != null and placed_b7.plant_data.id == "peashooter",
		"B7: Primary drag end must plant stored _drag_plant_id ('peashooter')")

	# B8: Cancelled sun swipe must NOT collect sun at release point
	var orb_pos: Vector2 = grid.cell_to_world_center(4, 4)
	var far_pos: Vector2 = grid.cell_to_world_center(4, 0)
	lawn._handle_spawn_sun(25, orb_pos, false)
	var sun_before_cancel: int = lawn.get_sun()
	touch.begin_pointer(0, far_pos)
	touch.end_pointer(0, orb_pos, true)
	_check(lawn.get_sun() == sun_before_cancel, "B8: Cancelled pointer release must NOT collect sun orb")

	# B8: Stale damage event must not overwrite nested Potato-Nut stage blast on zombie in same tick
	lawn.start_level(5)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(1, 3, "wall_nut")
	lawn.try_place_or_fuse(1, 3, "potato_mine")
	var pnut_b8: PlantEntity = lawn.get_plant_at(1, 3)
	lawn._handle_apply_direct_damage(pnut_b8.entity_id, 1325.0, "bite", -1, false, false) # 2675 HP (just above 2666.8)
	var z_b8: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 1, 4.1, 1) # 1100 armor
	# Fire a 20 dmg zombie pea at Potato-Nut AND a 20 dmg pea at Buckethead in the SAME tick!
	lawn._handle_spawn_projectile(LaneSimulator.Faction.HOSTILE, "zombie_pea", Vector2(3.6, 1.0), Vector2(-60.0, 0.0), 20.0, -1)
	lawn._handle_spawn_projectile(LaneSimulator.Faction.ALLY, "pea", Vector2(4.0, 1.0), Vector2(60.0, 0.0), 20.0, -1)
	lawn.step_simulation(LaneSimulator.FIXED_STEP)
	# Buckethead took 20 (pea) + 500 (Potato-Nut 2/3 stage blast) = 520 armor dmg -> armor must be 580, NOT overwritten to 1080!
	_check(is_equal_approx(z_b8.armor_hp, 580.0),
		"B8: Live simulator HP sync must preserve nested Potato-Nut stage blast damage (expected 580.0 armor, got %.1f)" % z_b8.armor_hp)


func _test_pvz2_intro_sun_arc_and_plant_food(lawn: LawnController, bus: Node) -> void:
	# 1. PvZ2 Intro Camera Pan + "READY... SET... PLANT!" + skip_level_intro()
	_intro_stages.clear()
	lawn.set_deterministic_mode(true, 1001)
	lawn.set_intro_enabled(true, true)
	lawn.start_level(2)
	_check(lawn.is_intro_active() and lawn.get_intro_stage() == "pan_zombies",
		"Intro must start in 'pan_zombies' stage when enabled")
	_check(lawn._intro_preview_container.get_child_count() >= 4,
		"Intro must spawn 4-6 preview zombies on the right street")
	lawn.step_simulation(0.90) # Past 0.85s pan_out
	_check(lawn._camera.position.x > 1250.0,
		"Intro camera must pan right to ~1260px showing incoming zombies (got %.1f)" % lawn._camera.position.x)
	lawn.step_simulation(0.70) # Past 0.65s hold -> enters pan_back
	_check(lawn.get_intro_stage() == "pan_back", "Intro must transition to 'pan_back'")
	lawn.step_simulation(0.95) # Past 0.85s pan_back -> enters ready
	_check(lawn.get_intro_stage() == "ready" and is_equal_approx(lawn._camera.position.x, 960.0),
		"Intro must pan camera back to 960 and enter 'ready'")
	lawn.step_simulation(0.55) # Past 0.50s ready -> set
	_check(lawn.get_intro_stage() == "set", "Intro must transition to 'set'")
	lawn.step_simulation(0.55) # Past 0.50s set -> plant (gameplay unlocks, preview zombies freed!)
	_check(not lawn.is_intro_active() and lawn.get_intro_stage() == "plant",
		"Intro must unlock gameplay at 'plant' stage")
	_check(lawn._intro_preview_container.get_child_count() == 0,
		"Preview zombies must be cleared when 'plant' fires")
	lawn.step_simulation(0.65) # Past 0.55s plant banner -> complete
	_check(lawn.get_intro_stage() == "complete", "Intro must finish at 'complete'")
	_check(_intro_stages == ["pan_zombies", "pan_back", "ready", "set", "plant", "complete"],
		"Intro stages must emit in exact sequence (got %s)" % str(_intro_stages))

	# Test skip_level_intro() mid-pan
	_intro_stages.clear()
	lawn.start_level(2)
	lawn.step_simulation(0.4)
	lawn.skip_level_intro()
	_check(not lawn.is_intro_active() and lawn.get_intro_stage() == "complete" and is_equal_approx(lawn._camera.position.x, 960.0),
		"skip_level_intro() must immediately complete intro and reset camera to home")
	lawn.set_intro_enabled(true, false)

	# 2. Arcing Sun Orbs targeting published HUD Sun Counter viewport position
	lawn.start_level(1)
	var grid: LawnGrid = lawn.get_lawn_grid()
	var touch: TouchInputController = lawn.get_touch_input()
	var xform: Transform2D = touch.get_global_transform_with_canvas()
	var hud_sun_world_expected: Vector2 = Vector2(108.0, 56.0)
	bus.emit_signal(&"sun_hud_target_updated", xform * hud_sun_world_expected)
	var spawn_world: Vector2 = grid.cell_to_world_center(2, 4)
	lawn._handle_spawn_sun(25, spawn_world, false)
	var orb_arc: SunOrb = lawn.get_active_sun_orbs()[0]
	var sun_before_arc: int = lawn.get_sun()
	var got_sun: int = lawn.collect_sun_at_world_pos(spawn_world)
	_check(got_sun == 25 and lawn.get_sun() == sun_before_arc + 25 and orb_arc.is_collected,
		"Arcing sun orb must credit +25 sun once and mark collected")
	_check(orb_arc.get_collect_target_world_pos().is_equal_approx(hud_sun_world_expected),
		"Sun orb must arc toward published sun_hud_target_updated position")
	_check(lawn.collect_sun_at_world_pos(spawn_world) == 0, "Collected sun orb must never double-collect")
	lawn.step_simulation(0.50) # Past 0.42s Bezier flight
	_check(orb_arc.is_expired, "Collected sun orb must complete Bezier arc and expire cleanly after 0.42s")

	# 3. Plant Food inventory, glowing Wave 2 zombie, orb drop, tap & 6.5s auto-collect
	_plant_food_events.clear()
	_plant_food_activated_ids.clear()
	lawn.start_level(2)
	lawn.add_sun(5000)
	_check(lawn.get_plant_food() == 1 and lawn.get_max_plant_food() == 4,
		"Level must start with 1 free Plant Food leaf (max 4)")

	# Spawn glowing Plant Food zombie, kill it -> drops emerald PlantFoodOrb -> tap collects (+1 -> 2)
	var pf_z: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 2, 5.0, 2, true)
	_check(pf_z.has_plant_food, "Glowing Plant Food zombie must set has_plant_food = true")
	var pf_drop_pos: Vector2 = pf_z.position
	lawn._handle_apply_direct_damage(pf_z.entity_id, 9999.0, "normal", -1, true, false)
	_check(lawn.get_active_plant_food_orbs().size() == 1,
		"Killing a Plant Food zombie must drop a collectible PlantFoodOrb")
	var pf_hud_expected: Vector2 = Vector2(114.0, 956.0)
	bus.emit_signal(&"plant_food_hud_target_updated", xform * pf_hud_expected)
	var pf_orb_1: PlantFoodOrb = lawn.get_active_plant_food_orbs()[0]
	var collected_pf: int = lawn.collect_plant_food_at_world_pos(pf_drop_pos)
	_check(collected_pf == 1 and lawn.get_plant_food() == 2,
		"Collecting PlantFoodOrb must increment Plant Food (1 -> 2)")
	_check(pf_orb_1.get_collect_target_world_pos().is_equal_approx(pf_hud_expected),
		"PlantFoodOrb must arc toward published plant_food_hud_target_updated position")

	# Second Plant Food zombie drop auto-collects after 6.5s so players never lose Plant Food
	var pf_z2: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 1, 6.0, 2, true)
	lawn._handle_apply_direct_damage(pf_z2.entity_id, 9999.0, "normal", -1, true, false)
	_check(lawn.get_active_plant_food_orbs().size() == 1, "Second Plant Food zombie drops orb")
	lawn.step_simulation(7.5) # 0.48s hop + 6.5s wait + 0.45s flight
	_check(lawn.get_plant_food() == 3, "Dropped PlantFoodOrb must auto-collect after 6.5s (2 -> 3, got %d)" % lawn.get_plant_food())

	# 4a. Plant Food Super: Gatling Machine-Gun Barrage (tap-to-apply on Peashooter) + Drag on Sun-Pea
	lawn.start_level(2)
	lawn.add_sun(5000)
	lawn.add_plant_food(3) # 4 leaves
	lawn.try_place_or_fuse(2, 1, "peashooter")
	var z_tank: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 2, 7.5, 1) # 1370 total HP
	bus.emit_signal(&"plant_food_selected", true)
	var pea_pos: Vector2 = grid.cell_to_world_center(2, 1)
	touch.begin_pointer(0, pea_pos)
	touch.end_pointer(0, pea_pos, false)
	_check(lawn.get_plant_food() == 3 and _plant_food_activated_ids.has("peashooter"),
		"Tap-applying Plant Food on Peashooter must consume 1 leaf and emit plant_food_activated")
	_check(lawn.get_plant_at(2, 1).is_plant_food_barrage_active(), "Peashooter Plant Food must start Gatling barrage")
	lawn.step_simulation(2.8) # All 30 rapid peas arrive (1.4s barrage + ~1.25s flight = 600+ dmg!)
	_check(z_tank.armor_hp <= 500.0, "Peashooter Gatling barrage must shred >= 600 bucket armor (got armor=%.1f)" % z_tank.armor_hp)

	# Drag-apply Plant Food on Sun-Pea -> Gatling + +50 sun burst
	lawn._seed_cooldowns["peashooter"] = 0.0
	lawn._seed_cooldowns["sunflower"] = 0.0
	lawn.try_place_or_fuse(0, 1, "peashooter")
	lawn.try_place_or_fuse(0, 1, "sunflower")
	var orbs_before_sp_pf: int = lawn.get_active_sun_orbs().size()
	var sp_vp: Vector2 = xform * (grid.cell_to_world_center(0, 1) + Vector2(0.0, 72.0))
	bus.emit_signal(&"plant_food_drag_started", 0, sp_vp)
	bus.emit_signal(&"plant_food_drag_moved", 0, sp_vp)
	bus.emit_signal(&"plant_food_drag_ended", 0, sp_vp, false)
	_check(lawn.get_plant_food() == 2 and lawn.get_plant_at(0, 1).is_plant_food_barrage_active(),
		"Touch-dragging Plant Food onto Sun-Pea must consume 1 leaf and trigger Gatling barrage")
	_check(lawn.get_active_sun_orbs().size() >= orbs_before_sp_pf + 2,
		"Sun-Pea Plant Food must also burst +50 bonus sun (2 orbs)")

	# 4b. Plant Food Super: Mega-Sun Fountain (+150 sun / 6 orbs on Sunflower)
	lawn._seed_cooldowns["sunflower"] = 0.0
	lawn.try_place_or_fuse(4, 1, "sunflower")
	var orbs_before_sf: int = lawn.get_active_sun_orbs().size()
	var sf_pf_res: Dictionary = lawn.try_activate_plant_food(4, 1)
	_check(str(sf_pf_res.get("super_type", "")) == "mega_sun" and lawn.get_active_sun_orbs().size() == orbs_before_sf + 6,
		"Sunflower Plant Food must burst 6 sun orbs (+150 sun)")

	# 4c. Plant Food Super: Iron Armor Shell (+4000 armor & full heal on Wall-nut, +12 volley on Pea-Nut)
	lawn.add_plant_food(3)
	lawn.try_place_or_fuse(3, 3, "wall_nut")
	var wn_pf: PlantEntity = lawn.get_plant_at(3, 3)
	lawn._handle_apply_direct_damage(wn_pf.entity_id, 2500.0, "bite", -1, false, false) # 4000 -> 1500 HP
	var wn_pf_res: Dictionary = lawn.try_activate_plant_food(3, 3)
	_check(str(wn_pf_res.get("super_type", "")) == "iron_armor" and is_equal_approx(wn_pf.current_hp, 4000.0) and wn_pf.has_iron_armor and is_equal_approx(wn_pf.iron_armor_hp, 4000.0),
		"Wall-nut Plant Food must full-heal to 4000 HP and grant 4000 Iron Armor")
	lawn._handle_apply_direct_damage(wn_pf.entity_id, 1500.0, "bite", -1, false, false)
	_check(is_equal_approx(wn_pf.iron_armor_hp, 2500.0) and is_equal_approx(wn_pf.current_hp, 4000.0),
		"Iron Armor must absorb bite damage before plant body HP")
	lawn._handle_apply_direct_damage(wn_pf.entity_id, 3000.0, "bite", -1, false, false)
	_check(not wn_pf.has_iron_armor and is_equal_approx(wn_pf.iron_armor_hp, 0.0) and is_equal_approx(wn_pf.current_hp, 3500.0),
		"Breaking Iron Armor must clear armor visual and overflow cleanly into body HP")

	# Pea-Nut gets BOTH Iron Armor AND 12-nut piercing volley!
	lawn._seed_cooldowns["peashooter"] = 0.0
	lawn._seed_cooldowns["wall_nut"] = 0.0
	lawn.try_place_or_fuse(1, 2, "peashooter")
	lawn.try_place_or_fuse(1, 2, "wall_nut")
	var pn_pf: PlantEntity = lawn.get_plant_at(1, 2)
	lawn.try_activate_plant_food(1, 2)
	_check(pn_pf.has_iron_armor and pn_pf.is_plant_food_barrage_active(),
		"Pea-Nut Plant Food must grant Iron Armor AND fire a 12-nut piercing volley")

	# 4d. Plant Food Super: Armed Landmine Launch (arms self + launches 2 armed Potato Mines)
	lawn.start_level(1)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(2, 2, "potato_mine")
	var pm_pf: PlantEntity = lawn.get_plant_at(2, 2)
	var pm_pf_res: Dictionary = lawn.try_activate_plant_food(2, 2)
	var pm_comp: PlantArmedLandmineBehavior = pm_pf.get_behavior_by_id("armed_landmine") as PlantArmedLandmineBehavior
	var armed_mines_on_board: int = 0
	for p_ent: PlantEntity in lawn.get_active_plants():
		if p_ent.plant_data.id == "potato_mine":
			var mb: PlantArmedLandmineBehavior = p_ent.get_behavior_by_id("armed_landmine") as PlantArmedLandmineBehavior
			if mb != null and mb.is_armed():
				armed_mines_on_board += 1
	_check(str(pm_pf_res.get("super_type", "")) == "mine_launch" and pm_comp.is_armed() and armed_mines_on_board == 3,
		"Potato Mine Plant Food must arm itself and launch 2 armed Potato Mines (total 3, got %d)" % armed_mines_on_board)

	# 4e. Plant Food Super: Instant Explosive 5x5 Mega-Blast (3600 dmg + 100 bonus sun on Sun-Bomb)
	lawn.start_level(1)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(2, 4, "sunflower")
	lawn.try_place_or_fuse(2, 4, "cherry_bomb") # -> sun_bomb (mid-1s fuse)
	var z_5x5: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 4, 6.2, 1) # 2 lanes + ~1.7 cols away (inside 5x5!)
	var sb_pf_res: Dictionary = lawn.try_activate_plant_food(2, 4)
	var sb_pf_sun: int = 0
	for orb: SunOrb in lawn.get_active_sun_orbs():
		sb_pf_sun += orb.amount
	_check(str(sb_pf_res.get("super_type", "")) == "mega_blast" and z_5x5.is_dead and sb_pf_sun == 125,
		"Sun-Bomb Plant Food must fire 5x5 3600 dmg mega-blast killing far zombie and awarding +125 sun (got %d)" % sb_pf_sun)

	# 5. Deterministic Wave 2 Plant Food zombie tagging
	lawn.start_level(1)
	lawn.step_simulation(15.2) # Wave 1
	for z_w1: ZombieEntity in lawn.get_active_zombies():
		lawn._handle_apply_direct_damage(z_w1.entity_id, 9999.0, "normal", -1, true, false)
	lawn.step_simulation(6.5) # Advance to Wave 2 & spawn Wave 2 zombies
	var found_w2_pf_zombie: bool = false
	for z_w2: ZombieEntity in lawn.get_active_zombies():
		if z_w2.wave_index == 2 and z_w2.has_plant_food:
			found_w2_pf_zombie = true
			break
	_check(found_w2_pf_zombie, "Wave 2 must deterministically spawn a glowing Plant Food zombie")

	# 6. PvZ2 Overhaul Regressions (B4 pause guards, B5 duplicate barrage & cancel, B6 mutual exclusion, B7 stop_level during intro)
	# B4: Pause guards on try_activate_plant_food, collect_sun_at_world_pos, collect_plant_food_at_world_pos
	lawn.start_level(1)
	lawn.add_sun(500)
	lawn.try_place_or_fuse(0, 1, "peashooter")
	var sun_pos_b4: Vector2 = grid.cell_to_world_center(1, 2)
	lawn._handle_spawn_sun(25, sun_pos_b4, false)
	var pf_z_b4: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 2, 5.0, 2, true)
	var pf_pos_b4: Vector2 = pf_z_b4.position
	lawn._handle_apply_direct_damage(pf_z_b4.entity_id, 9999.0, "normal", -1, true, false)
	var sun_before_pause: int = lawn.get_sun()
	var pf_before_pause: int = lawn.get_plant_food()
	paused = true
	var pf_paused_res: Dictionary = lawn.try_activate_plant_food(0, 1)
	var pf_paused_ok: bool = (pf_paused_res.get("ok", false) == true)
	_check(not pf_paused_ok and str(pf_paused_res.get("reason", "")) == "paused" and lawn.get_plant_food() == pf_before_pause,
		"B4: try_activate_plant_food must reject cleanly without spending leaf while paused")
	_check(lawn.collect_sun_at_world_pos(sun_pos_b4) == 0 and lawn.get_sun() == sun_before_pause,
		"B4: collect_sun_at_world_pos must no-op while paused")
	_check(lawn.collect_plant_food_at_world_pos(pf_pos_b4) == 0 and lawn.get_plant_food() == pf_before_pause,
		"B4: collect_plant_food_at_world_pos must no-op while paused")
	paused = false

	# B5: Repeated Plant Food rejects while Gatling barrage active (zero leaf spent) + cancels on shovel/fusion
	lawn.add_plant_food(3)
	var pf_start_b5: int = lawn.get_plant_food()
	var first_barrage: Dictionary = lawn.try_activate_plant_food(0, 1)
	var first_ok: bool = (first_barrage.get("ok", false) == true)
	var dup_barrage: Dictionary = lawn.try_activate_plant_food(0, 1)
	var dup_ok: bool = (dup_barrage.get("ok", false) == true)
	_check(first_ok and not dup_ok and str(dup_barrage.get("reason", "")) == "super_already_active" and lawn.get_plant_food() == pf_start_b5 - 1,
		"B5: Repeated Plant Food during active barrage must reject without spending a second leaf")
	var barraging_plant: PlantEntity = lawn.get_plant_at(0, 1)
	_check(lawn.try_shovel(0, 1) and not barraging_plant.is_plant_food_barrage_active(),
		"B5: Shoveling a barraging plant must explicitly cancel its active PlantFoodSuperBehavior")

	# B6: Multitouch Plant Food vs seed/shovel mutual exclusion
	var vp_b6: Vector2 = xform * grid.cell_to_world_center(3, 3)
	bus.emit_signal(&"plant_food_drag_started", -1, vp_b6)
	_check(lawn._plant_food_drag_active, "B6: Plant Food drag starts cleanly")
	bus.emit_signal(&"seed_selected", "sunflower")
	_check(not lawn._plant_food_drag_active and lawn._selected_seed_id == "sunflower",
		"B6: Selecting a seed must cancel active Plant Food drag state")
	bus.emit_signal(&"seed_drag_started", "peashooter", -1, vp_b6)
	_check(lawn._drag_active, "B6: Seed drag starts cleanly")
	bus.emit_signal(&"plant_food_selected", true)
	_check(not lawn._drag_active and lawn._plant_food_selected,
		"B6: Selecting Plant Food must cancel active seed drag state")

	# B7: stop_level() during active intro must emit level_intro_stage_changed("complete")
	_intro_stages.clear()
	lawn.set_intro_enabled(true, true)
	lawn.start_level(1)
	lawn.step_simulation(2.5) # Inside 'ready' stage
	_check(lawn.is_intro_active() and lawn.get_intro_stage() == "ready", "B7: Intro reaches 'ready' stage")
	lawn.stop_level()
	_check(not lawn.is_intro_active() and lawn.get_intro_stage() == "complete" and not _intro_stages.is_empty() and _intro_stages[-1] == "complete",
		"B7: stop_level() during intro must emit level_intro_stage_changed('complete') so HUD clears READY/SET banner")
	lawn.set_intro_enabled(true, false)


func _test_new_fusions_expansion(lawn: LawnController, _reg: Node) -> void:
	lawn.set_deterministic_mode(true, 900)

	# 0. Unlock-level gating for Tier-2 and Tier-3 authentic expansion fusions
	lawn.start_level(1)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(0, 1, "peashooter")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(0, 1, "peashooter") # Repeater unlocks Lv 1
	lawn._seed_cooldowns.clear()
	var locked_sp: Dictionary = lawn.try_place_or_fuse(0, 1, "peashooter") # Split Pea unlocks Lv 2
	var locked_sp_ok: bool = (locked_sp.get("ok", false) == true)
	_check(not locked_sp_ok and lawn.get_plant_at(0, 1).plant_data.id == "double_shooter",
		"Tier-2 Split Pea fusion must be rejected on Level 1 (unlock_level=2)")

	lawn.start_level(2)
	lawn.add_sun(5000)
	lawn.try_place_or_fuse(0, 1, "peashooter")
	lawn.try_place_or_fuse(0, 1, "cherry_bomb")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(0, 1, "peashooter") # Double Cherry-Pea unlocks Lv 2
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(0, 1, "peashooter") # Cherry Split unlocks Lv 2
	_check(lawn.get_plant_at(0, 1).plant_data.id == "cherry_split",
		"Double Cherry-Pea + Peashooter must fuse into authentic cherry_split on Level 2")
	lawn._seed_cooldowns.clear()
	var locked_cg: Dictionary = lawn.try_place_or_fuse(0, 1, "peashooter") # Cherry Gatling unlocks Lv 3
	var locked_cg_ok: bool = (locked_cg.get("ok", false) == true)
	_check(not locked_cg_ok and lawn.get_plant_at(0, 1).plant_data.id == "cherry_split",
		"Tier-3 Cherry Gatling fusion must be rejected on Level 2 (unlock_level=3)")

	# 1. Self-Fusions: Repeater (peashooter+peashooter), Twin Sunflower (sunflower+sunflower), Giant Wall-nut (wall_nut+wall_nut)
	lawn.start_level(5)
	lawn.add_sun(9000)
	lawn.try_place_or_fuse(0, 1, "peashooter")
	lawn._seed_cooldowns.clear()
	var f_rep: Dictionary = lawn.try_place_or_fuse(0, 1, "peashooter")
	var rep: PlantEntity = lawn.get_plant_at(0, 1)
	_check(str(f_rep.get("action", "")) == "fused" and rep != null and rep.plant_data.id == "double_shooter",
		"Peashooter + Peashooter must fuse into double_shooter (Repeater)")

	lawn.try_place_or_fuse(1, 0, "sunflower")
	lawn._seed_cooldowns.clear()
	var f_tsf: Dictionary = lawn.try_place_or_fuse(1, 0, "sunflower")
	var tsf: PlantEntity = lawn.get_plant_at(1, 0)
	_check(str(f_tsf.get("action", "")) == "fused" and tsf != null and tsf.plant_data.id == "twin_sunflower",
		"Sunflower + Sunflower must fuse into twin_sunflower")

	lawn.try_place_or_fuse(2, 3, "wall_nut")
	lawn._seed_cooldowns.clear()
	var f_bwn: Dictionary = lawn.try_place_or_fuse(2, 3, "wall_nut")
	var bwn: PlantEntity = lawn.get_plant_at(2, 3)
	_check(str(f_bwn.get("action", "")) == "fused" and bwn != null and bwn.plant_data.id == "big_wall_nut" and is_equal_approx(bwn.max_hp, 8000.0),
		"Wall-nut + Wall-nut must fuse into 8000 HP big_wall_nut")

	# 2. Authentic 4-tier Pea Chain: Repeater -> Split Pea -> Gatling Pea (exact 4-hit volley & 1.50s cadence!)
	lawn._seed_cooldowns.clear()
	var f_sp: Dictionary = lawn.try_place_or_fuse(0, 1, "peashooter")
	var sp: PlantEntity = lawn.get_plant_at(0, 1)
	_check(str(f_sp.get("action", "")) == "fused" and sp != null and sp.plant_data.id == "split_pea",
		"Repeater + Peashooter must fuse into authentic Tier-2 split_pea")
	lawn._seed_cooldowns.clear()
	var f_gat: Dictionary = lawn.try_place_or_fuse(0, 1, "peashooter")
	var gat: PlantEntity = lawn.get_plant_at(0, 1)
	_check(str(f_gat.get("action", "")) == "fused" and gat != null and gat.plant_data.id == "gatling_pea",
		"Split Pea + Peashooter must fuse into authentic Tier-2 gatling_pea")
	var z_gat: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 0, 5.2, 1)
	lawn.step_simulation(1.65) # First 4-shot volley (4 x 20 = 80 dmg -> 1020 armor)
	_check(is_equal_approx(z_gat.armor_hp, 1020.0),
		"Gatling Pea single volley must land exact 4 hits (80 dmg -> 1020 armor, got %.1f)" % z_gat.armor_hp)
	lawn.step_simulation(1.50) # Second 4-shot volley fires on exact 1.50s cadence!
	_check(is_equal_approx(z_gat.armor_hp, 940.0),
		"Gatling Pea 4-shot volley must repeat on exact 1.50s cadence (160 total dmg -> 940 armor, got %.1f)" % z_gat.armor_hp)

	# 2b. Giant Wall-nut regeneration & targeted thorn reflection (biter only, not distant non-biter)
	lawn._handle_apply_direct_damage(bwn.entity_id, 500.0, "normal", -1, false, false) # 8000 -> 7500
	var bwn_hp_damaged: float = bwn.current_hp
	lawn.step_simulation(2.0) # Regrows ~30 HP
	_check(bwn.current_hp > bwn_hp_damaged + 20.0,
		"Giant Wall-nut must regenerate HP over time (%.1f -> %.1f)" % [bwn_hp_damaged, bwn.current_hp])
	var z_biter: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 2, 3.85, 1)
	var z_rear: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 2, 4.18, 1)
	lawn._handle_apply_direct_damage(bwn.entity_id, 20.0, "bite", z_biter.entity_id, false, false)
	_check(is_equal_approx(z_biter.armor_hp, 1075.0) and is_equal_approx(z_rear.armor_hp, 1100.0),
		"Giant Wall-nut reflection must hit only the closest biter (biter=%.1f, rear=%.1f)" % [z_biter.armor_hp, z_rear.armor_hp])

	# 3. Tier-2 Double Cherry-Pea -> Cherry Split -> Tier-3 Cherry Gatling (all authentic routes!)
	lawn.start_level(5)
	lawn.add_sun(9000)
	lawn.try_place_or_fuse(0, 1, "peashooter")
	lawn.try_place_or_fuse(0, 1, "cherry_bomb")
	lawn._seed_cooldowns.clear()
	var f_dc1: Dictionary = lawn.try_place_or_fuse(0, 1, "peashooter")
	var dc1: PlantEntity = lawn.get_plant_at(0, 1)
	_check(str(f_dc1.get("action", "")) == "fused" and dc1 != null and dc1.plant_data.id == "double_cherry",
		"Cherry-Pea + Peashooter must fuse into Tier-2 double_cherry")
	lawn._seed_cooldowns.clear()
	var f_cs1: Dictionary = lawn.try_place_or_fuse(0, 1, "peashooter")
	var cs1: PlantEntity = lawn.get_plant_at(0, 1)
	_check(str(f_cs1.get("action", "")) == "fused" and cs1 != null and cs1.plant_data.id == "cherry_split",
		"Double Cherry-Pea + Peashooter must fuse into authentic Tier-2 cherry_split")
	lawn._seed_cooldowns.clear()
	var f_cg1: Dictionary = lawn.try_place_or_fuse(0, 1, "peashooter")
	var cg1: PlantEntity = lawn.get_plant_at(0, 1)
	_check(str(f_cg1.get("action", "")) == "fused" and cg1 != null and cg1.plant_data.id == "cherry_gatling",
		"Cherry Split + Peashooter must fuse into Tier-3 cherry_gatling")

	# Alternate routes: Repeater + Cherry Bomb -> double_cherry, Split Pea + Cherry Bomb -> cherry_split, Gatling Pea + Cherry Bomb -> cherry_gatling
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(1, 1, "peashooter")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(1, 1, "peashooter")
	lawn._seed_cooldowns.clear()
	var f_dc2: Dictionary = lawn.try_place_or_fuse(1, 1, "cherry_bomb")
	_check(str(f_dc2.get("action", "")) == "fused" and lawn.get_plant_at(1, 1).plant_data.id == "double_cherry",
		"Repeater + Cherry Bomb alternate route must produce double_cherry")

	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(2, 1, "peashooter")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(2, 1, "peashooter")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(2, 1, "peashooter") # split_pea
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(2, 1, "peashooter") # gatling_pea
	lawn._seed_cooldowns.clear()
	var f_cg2: Dictionary = lawn.try_place_or_fuse(2, 1, "cherry_bomb")
	_check(str(f_cg2.get("action", "")) == "fused" and lawn.get_plant_at(2, 1).plant_data.id == "cherry_gatling",
		"Gatling Pea + Cherry Bomb alternate route must produce cherry_gatling")

	# 4. Ultimate Super Sun-Nut (sun_nut + wall_nut) & Twin Sun-Pea (both primary & alternate routes)
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(3, 3, "sunflower")
	lawn.try_place_or_fuse(3, 3, "wall_nut")
	lawn._seed_cooldowns.clear()
	var f_ssn: Dictionary = lawn.try_place_or_fuse(3, 3, "wall_nut")
	var ssn: PlantEntity = lawn.get_plant_at(3, 3)
	_check(str(f_ssn.get("action", "")) == "fused" and ssn != null and ssn.plant_data.id == "super_sun_nut" and is_equal_approx(ssn.max_hp, 6000.0),
		"Sun-Nut + Wall-nut must fuse into 6000 HP Ultimate super_sun_nut")

	# Verify Super Sun-Nut knockback + solar pulse NEVER permanently stalls a zombie!
	var z_ssn: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 3, 4.6, 1)
	lawn.step_simulation(6.5)
	_check(z_ssn.current_hp <= 250.0 and z_ssn.pos_cell.x < 4.30,
		"Super Sun-Nut solar knockback must deal pulse damage AND allow zombies to advance (hp=%.1f, x=%.2f)" % [z_ssn.current_hp, z_ssn.pos_cell.x])

	# Twin Sun-Pea primary route (Sun-Pea + Sunflower) AND alternate route (Twin Sunflower + Peashooter)
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(4, 0, "peashooter")
	lawn.try_place_or_fuse(4, 0, "sunflower")
	lawn._seed_cooldowns.clear()
	var f_tsp1: Dictionary = lawn.try_place_or_fuse(4, 0, "sunflower")
	_check(str(f_tsp1.get("action", "")) == "fused" and lawn.get_plant_at(4, 0).plant_data.id == "twin_sun_pea",
		"Sun-Pea + Sunflower primary route must fuse into Tier-2 twin_sun_pea")

	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(3, 0, "sunflower")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(3, 0, "sunflower")
	lawn._seed_cooldowns.clear()
	var f_tsp2: Dictionary = lawn.try_place_or_fuse(3, 0, "peashooter")
	_check(str(f_tsp2.get("action", "")) == "fused" and lawn.get_plant_at(3, 0).plant_data.id == "twin_sun_pea",
		"Twin Sunflower + Peashooter alternate route must fuse into Tier-2 twin_sun_pea")

	# 5. Explosive Pea-Nut (pea_nut + cherry_bomb AND cherry_nut + peashooter) -> deterministic piercing + adjacent splash!
	lawn.set_deterministic_mode(true, 901)
	lawn.start_level(5)
	lawn.add_sun(9000)
	lawn.try_place_or_fuse(4, 1, "peashooter")
	lawn.try_place_or_fuse(4, 1, "wall_nut")
	lawn._seed_cooldowns.clear()
	var f_cpn1: Dictionary = lawn.try_place_or_fuse(4, 1, "cherry_bomb")
	var cpn1: PlantEntity = lawn.get_plant_at(4, 1)
	_check(str(f_cpn1.get("action", "")) == "fused" and cpn1 != null and cpn1.plant_data.id == "cherry_pea_nut" and is_equal_approx(cpn1.max_hp, 5000.0),
		"Pea-Nut + Cherry Bomb must fuse into 5000 HP cherry_pea_nut")

	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(1, 2, "wall_nut")
	lawn.try_place_or_fuse(1, 2, "cherry_bomb")
	lawn._seed_cooldowns.clear()
	var f_cpn2: Dictionary = lawn.try_place_or_fuse(1, 2, "peashooter")
	_check(str(f_cpn2.get("action", "")) == "fused" and lawn.get_plant_at(1, 2).plant_data.id == "cherry_pea_nut",
		"Cherry-Nut + Peashooter alternate route must fuse into cherry_pea_nut")

	# Verify Explosive Pea-Nut's rolling_cherry_nut pierces two zombies in lane 4 AND splashes adjacent lane 3!
	var z_rc1: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 4, 3.0, 1)
	var z_rc2: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 4, 4.1, 1)
	var z_rc_adj: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 3, 3.0, 1)
	lawn.step_simulation(4.2)
	_check(z_rc1.armor_hp < 1100.0 and z_rc2.armor_hp < 1100.0 and z_rc_adj.armor_hp < 1100.0,
		"Explosive Pea-Nut rolling_cherry_nut must pierce lane zombies AND splash adjacent lane (armors: %.1f, %.1f, adj=%.1f)" % [z_rc1.armor_hp, z_rc2.armor_hp, z_rc_adj.armor_hp])

	# 6. Plant Food coverage on new Tier-2 / Tier-3 fusions: Super Sun-Nut, Explosive Pea-Nut, Cherry Gatling
	lawn.set_deterministic_mode(true, 902)
	lawn.start_level(5)
	lawn.add_sun(9000)
	lawn.add_plant_food(3)
	# Super Sun-Nut gets BOTH Iron Armor + 6-orb Sun Fountain!
	lawn.try_place_or_fuse(0, 3, "sunflower")
	lawn.try_place_or_fuse(0, 3, "wall_nut")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(0, 3, "wall_nut")
	var ssn_pf: PlantEntity = lawn.get_plant_at(0, 3)
	var orbs_before_ssn: int = lawn.get_active_sun_orbs().size()
	var pf_ssn_res: Dictionary = lawn.try_activate_plant_food(0, 3)
	_check(str(pf_ssn_res.get("super_type", "")) == "iron_armor" and ssn_pf.has_iron_armor and lawn.get_active_sun_orbs().size() == orbs_before_ssn + 6,
		"Super Sun-Nut Plant Food must grant Iron Armor AND burst 6 sun orbs (+150 sun)")

	# Explosive Pea-Nut gets Iron Armor + 8-shot rolling cherry nut barrage!
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(1, 2, "peashooter")
	lawn.try_place_or_fuse(1, 2, "wall_nut")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(1, 2, "cherry_bomb")
	var cpn_pf: PlantEntity = lawn.get_plant_at(1, 2)
	var pf_cpn_res: Dictionary = lawn.try_activate_plant_food(1, 2)
	_check(str(pf_cpn_res.get("super_type", "")) == "iron_armor" and cpn_pf.has_iron_armor and cpn_pf.is_plant_food_barrage_active(),
		"Explosive Pea-Nut Plant Food must grant Iron Armor AND launch rolling_cherry_nut barrage")

	# Cherry Gatling gets 20-shot barrage with secondary super_cherry_bomb rolls!
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(2, 1, "peashooter")
	lawn.try_place_or_fuse(2, 1, "cherry_bomb")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(2, 1, "peashooter") # double_cherry
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(2, 1, "peashooter") # cherry_split
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(2, 1, "peashooter") # cherry_gatling
	var cg_pf: PlantEntity = lawn.get_plant_at(2, 1)
	var z_cg_pf: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 2, 5.0, 1)
	var z_cg_adj: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 3, 5.0, 1)
	var pf_cg_res: Dictionary = lawn.try_activate_plant_food(2, 1)
	lawn.step_simulation(2.2)
	_check(str(pf_cg_res.get("super_type", "")) == "gatling" and z_cg_pf.is_dead and z_cg_adj.armor_hp < 1100.0,
		"Cherry Gatling Plant Food must fire 20-shot barrage including explosive Super Cherries splashing adjacent lane (adj armor=%.1f)" % z_cg_adj.armor_hp)

	# 7. Wave A: Obsidian Wall-nut (both routes + tall Pole Vaulter block), Wave-2 Hybrid Zombies & Level 1-6!
	lawn.set_deterministic_mode(true, 906)
	lawn.start_level(6)
	lawn.add_sun(9000)
	_check(lawn.get_current_level_number() == 6, "Level 1-6 (Hybrid Bastion) must start cleanly")
	_check(BlenderAtlasCache.get_cached_estimated_astc_mib() < 64.0, "Level 1-6 preloaded Blender ASTC VRAM must stay < 64 MiB")
	# Route 1: Big Wall-nut + Cherry-Nut -> Obsidian Wall-nut (via Cherry Pea-Nut + Wall-nut alt route too!)
	lawn.try_place_or_fuse(0, 3, "peashooter")
	lawn.try_place_or_fuse(0, 3, "wall_nut")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(0, 3, "cherry_bomb")
	lawn._seed_cooldowns.clear()
	var f_obs: Dictionary = lawn.try_place_or_fuse(0, 3, "wall_nut")
	var obs: PlantEntity = lawn.get_plant_at(0, 3)
	_check(str(f_obs.get("action", "")) == "fused" and obs != null and obs.plant_data.id == "obsidian_wall_nut" and is_equal_approx(obs.max_hp, 12000.0),
		"Cherry Pea-Nut + Wall-nut must fuse into 12000 HP tall obsidian_wall_nut")
	# Verify tall tag blocks Pole Vaulter AND damage_reflect hurts biting zombie!
	var pv_obs: ZombieEntity = lawn.spawn_zombie_direct("polevaulter_zombie", 0, 4.1, 1)
	lawn.step_simulation(3.5)
	_check(pv_obs.pos_cell.x > 3.15 and pv_obs.current_hp < pv_obs.max_hp,
		"Obsidian Wall-nut must block Pole Vaulter (tall tag) AND reflect magma thorns (x=%.2f, hp=%.1f)" % [pv_obs.pos_cell.x, pv_obs.current_hp])
	# Verify Sun-Nut Zombie drops +100 Sun orb on death!
	var orbs_before_snz: int = lawn.get_active_sun_orbs().size()
	var snz: ZombieEntity = lawn.spawn_zombie_direct("sun_nut_zombie", 2, 5.0, 1)
	lawn._handle_apply_direct_damage(snz.entity_id, 5000.0, "normal", -1, true, false)
	_check(snz.is_dead and lawn.get_active_sun_orbs().size() == orbs_before_snz + 1,
		"Sun-Nut Zombie must spawn +100 Sun bounty orb on death")
	# Verify Cherry-Shooter Zombie fires explosive zombie_cherry_pea at plants!
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(3, 1, "wall_nut")
	var wn_target: PlantEntity = lawn.get_plant_at(3, 1)
	var _csz: ZombieEntity = lawn.spawn_zombie_direct("cherry_shooter_zombie", 3, 6.5, 1)
	lawn.step_simulation(4.0)
	_check(wn_target.current_hp < wn_target.max_hp,
		"Cherry-Shooter Zombie must shoot explosive Cherry Peas damaging lane plants (hp=%.1f)" % wn_target.current_hp)
	# Verify Bucket-Nut Zombie spawns with 2200 Armor HP!
	var bnz: ZombieEntity = lawn.spawn_zombie_direct("bucket_nut_zombie", 4, 7.0, 1)
	_check(is_equal_approx(bnz.max_armor_hp, 2200.0) and is_equal_approx(bnz.max_hp, 270.0),
		"Bucket-Nut Zombie must have authentic 270 HP + 2200 Armor HP")

	# 8. Wave B: Split Pea bidirectional volleys, Ultimate Sun-Nut, Screen Door shield-vs-splash, Cherry Paper enrage & Level 1-7!
	lawn.set_deterministic_mode(true, 907)
	lawn.start_level(7)
	lawn.add_sun(9000)
	_check(lawn.get_current_level_number() == 7, "Level 1-7 (Shield & Fury) must start cleanly")
	# Place Split Pea at col 4 -> verify simultaneous forward (1 pea) AND rear (2 peas) hits!
	lawn.try_place_or_fuse(0, 4, "peashooter")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(0, 4, "peashooter")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(0, 4, "peashooter") # split_pea
	var z_front_sp: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 0, 6.5, 1)
	var z_back_sp: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 0, 1.5, 1)
	lawn.step_simulation(1.75)
	_check(z_front_sp.armor_hp <= 1080.0 and z_back_sp.armor_hp <= 1060.0,
		"Split Pea must hit BOTH forward (1 pea) and rear (2 peas) zombies (front=%.1f, rear=%.1f)" % [z_front_sp.armor_hp, z_back_sp.armor_hp])

	# Ultimate Sun-Nut (super_sun_nut + wall_nut -> 4000 HP + regrow_or_heal)
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(1, 3, "sunflower")
	lawn.try_place_or_fuse(1, 3, "wall_nut")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(1, 3, "wall_nut") # super_sun_nut
	lawn._seed_cooldowns.clear()
	var f_usn: Dictionary = lawn.try_place_or_fuse(1, 3, "wall_nut") # ultimate_sun_nut
	var usn: PlantEntity = lawn.get_plant_at(1, 3)
	_check(str(f_usn.get("action", "")) == "fused" and usn != null and usn.plant_data.id == "ultimate_sun_nut",
		"Super Sun-Nut + Wall-nut must fuse into Tier-3 ultimate_sun_nut")

	# Screen Door Zombie: linear damage hits second_armor first, splash/explosion bypasses second_armor to body HP!
	var dz: ZombieEntity = lawn.spawn_zombie_direct("door_zombie", 2, 5.5, 1)
	lawn._handle_apply_direct_damage(dz.entity_id, 100.0, "normal", -1, false, false)
	_check(is_equal_approx(dz.second_armor_hp, 1000.0) and is_equal_approx(dz.current_hp, 270.0),
		"Screen Door must absorb linear damage before body HP (door=%.1f, hp=%.1f)" % [dz.second_armor_hp, dz.current_hp])
	lawn._handle_apply_direct_damage(dz.entity_id, 50.0, "splash", -1, false, false)
	_check(is_equal_approx(dz.second_armor_hp, 1000.0) and is_equal_approx(dz.current_hp, 220.0),
		"Splash damage must pierce Screen Door shield directly into body HP (door=%.1f, hp=%.1f)" % [dz.second_armor_hp, dz.current_hp])

	# Cherry Newspaper Zombie: breaking 200 HP second_armor triggers 2.4x speed & 2.0x DPS berserk rage
	# AND preserves ShieldBreak playback -> transitions cleanly into paperless WalkNoProp!
	var cpz: ZombieEntity = lawn.spawn_zombie_direct("cherry_paper_zombie", 3, 6.0, 1)
	var pre_speed: float = cpz.get_effective_move_speed()
	lawn._handle_apply_direct_damage(cpz.entity_id, 200.0, "normal", -1, false, false)
	_check(cpz.second_armor_hp <= 0.0 and cpz.get_effective_move_speed() > pre_speed * 2.1 and is_equal_approx(cpz.dps_multiplier, 2.0),
		"Breaking Cherry Newspaper second_armor must trigger 2.4x speed + 2.0x DPS enrage (spd %.3f -> %.3f)" % [pre_speed, cpz.get_effective_move_speed()])
	if cpz.rig != null and cpz.rig.get_blender_sprite() != null:
		_check(cpz.rig.get_blender_sprite().animation == &"ShieldBreak",
			"Enrage speed sync must NOT interrupt Cherry Newspaper ShieldBreak animation (got %s)" % String(cpz.rig.get_blender_sprite().animation))
		cpz.rig._on_blender_animation_finished()
		_check(cpz.rig.get_blender_sprite().animation == &"WalkNoProp",
			"Cherry Newspaper must transition to paperless WalkNoProp after ShieldBreak (got %s)" % String(cpz.rig.get_blender_sprite().animation))

	# Split Pea non-overlapping bidirectional partition: zombie 0.25 cells behind triggers ONLY rear shots (0 forward)
	lawn.start_level(7)
	lawn.add_sun(5000)
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(0, 4, "peashooter")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(0, 4, "peashooter")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(0, 4, "peashooter") # split_pea at col 4
	var z_behind: ZombieEntity = lawn.spawn_zombie_direct("wall_nut_zombie", 0, 3.75, 1)
	var behind_hp_before: float = z_behind.current_hp + z_behind.armor_hp
	lawn.step_simulation(0.75)
	var fwd_shots: int = 0
	for p_ent: ProjectileEntity in lawn.get_active_projectiles():
		if p_ent.vel_cell.x > 0.0:
			fwd_shots += 1
	var behind_damaged: bool = (z_behind.current_hp + z_behind.armor_hp) < behind_hp_before
	_check(behind_damaged and fwd_shots == 0,
		"Split Pea must hit zombie strictly behind it with rear volley and waste 0 forward shots (damaged=%s fwd=%d)" % [str(behind_damaged), fwd_shots])

	# Bucket Pole Vaulter: spawns with 720 HP + 1100 Bucket Armor, mid-vault bucket break swaps cleanly to poleless polevaulter on land!
	var bpv: ZombieEntity = lawn.spawn_zombie_direct("bucket_polevaulter_zombie", 4, 5.2, 1)
	_check(is_equal_approx(bpv.max_hp, 720.0) and is_equal_approx(bpv.max_armor_hp, 1100.0),
		"Bucket Pole Vaulter must have authentic 720 HP + 1100 Bucket Armor")
	if bpv.rig != null and bpv.rig.get_blender_sprite() != null:
		bpv.rig.play_vault(0.6)
		bpv.rig.set_armor_stage(2, true)
		bpv.rig._on_vault_finished()
		_check(bpv.rig.get_blender_sprite().animation == &"WalkNoProp",
			"Bucket Pole Vaulter losing bucket mid-vault must land into poleless WalkNoProp (got %s)" % String(bpv.rig.get_blender_sprite().animation))
	BlenderAtlasCache.clear_cache()


func _test_wave_c_chomper_fusions_and_level8(lawn: LawnController) -> void:
	lawn.set_deterministic_mode(true, 900)
	lawn.start_level(8)
	lawn.add_sun(9000)
	lawn.add_plant_food(3)
	_check(lawn.get_current_level_number() == 8 and lawn.get_wave_manager().get_total_waves() == 20,
		"Level 1-8 (Iron Siege) must load with 20 waves")

	# 1. Base Chomper: swallows normal_zombie whole -> enters CHEWING -> exits cleanly after 16s!
	lawn._seed_cooldowns.clear()
	var pl_ch: Dictionary = lawn.try_place_or_fuse(0, 2, "chomper")
	var ch: PlantEntity = lawn.get_plant_at(0, 2)
	_check(str(pl_ch.get("action", "")) == "planted" and ch != null and ch.plant_data.id == "chomper",
		"Chomper must plant cleanly on Level 1-8 with 6th base seed")
	var z_meal: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 0, 3.2, 1)
	lawn.step_simulation(0.65)
	_check(z_meal.is_dead and ch.is_chewing(),
		"Chomper must swallow normal_zombie whole and enter CHEWING state")
	# Plant Food on chewing Chomper ("chomp_feast"): immediately finishes chew + devours up to 3 zombies ahead!
	var z_pf1: ZombieEntity = lawn.spawn_zombie_direct("cone_zombie", 0, 4.5, 1)
	var z_pf2: ZombieEntity = lawn.spawn_zombie_direct("bucket_zombie", 0, 6.0, 1)
	var pf_ch_res: Dictionary = lawn.try_activate_plant_food(0, 2)
	_check(str(pf_ch_res.get("super_type", "")) == "chomp_feast" and not ch.is_chewing() and z_pf1.is_dead and z_pf2.is_dead,
		"Chomper Plant Food 'chomp_feast' must finish chewing and devour zombies down-lane")

	# 2. Base Chomper vs Elite (Cherry Newspaper): does NOT swallow; deals 150 armor-piercing bite!
	var z_elite: ZombieEntity = lawn.spawn_zombie_direct("cherry_paper_zombie", 0, 3.1, 1)
	var elite_hp_before: float = z_elite.current_hp
	lawn.step_simulation(0.75)
	_check(not z_elite.is_dead and not ch.is_chewing() and z_elite.current_hp < elite_hp_before,
		"Base Chomper must bite elite Cherry Newspaper for direct HP damage instead of swallowing (hp %.1f -> %.1f)" % [elite_hp_before, z_elite.current_hp])

	# 3. Sun Chomper: swallows zombie -> awards +100 sun immediately!
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(1, 2, "chomper")
	lawn.try_place_or_fuse(1, 2, "sunflower")
	var sun_ch: PlantEntity = lawn.get_plant_at(1, 2)
	_check(sun_ch != null and sun_ch.plant_data.id == "sun_chomper", "Chomper + Sunflower must fuse into sun_chomper")
	var sun_orbs_before: int = lawn.get_active_sun_orbs().size()
	var z_sun_meal: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 1, 3.2, 1)
	lawn.step_simulation(0.65)
	var bonus_sun_found: bool = false
	for orb: SunOrb in lawn.get_active_sun_orbs():
		if orb.amount >= 100:
			bonus_sun_found = true
			break
	_check(z_sun_meal.is_dead and lawn.get_active_sun_orbs().size() > sun_orbs_before and bonus_sun_found,
		"Sun Chomper must devour zombie and burst +100 Sun")

	# 4. Nut Chomper: heals +1000 HP on devour!
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(2, 2, "wall_nut")
	lawn.try_place_or_fuse(2, 2, "chomper")
	var nut_ch: PlantEntity = lawn.get_plant_at(2, 2)
	_check(nut_ch != null and nut_ch.plant_data.id == "nut_chomper" and is_equal_approx(nut_ch.max_hp, 4000.0),
		"Wall-nut + Chomper must fuse into 4,000 HP nut_chomper")
	lawn._handle_apply_direct_damage(nut_ch.entity_id, 2000.0, "bite", -1, false, false)
	var hp_after_dmg: float = nut_ch.current_hp
	var z_nut_meal: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 2, 3.2, 1)
	lawn.step_simulation(0.65)
	_check(z_nut_meal.is_dead and nut_ch.current_hp >= hp_after_dmg + 950.0,
		"Nut Chomper must heal +1,000 HP on devour (%.1f -> %.1f)" % [hp_after_dmg, nut_ch.current_hp])

	# 5. Pea Chomper: spits chomper_pea while chewing!
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(3, 2, "peashooter")
	lawn.try_place_or_fuse(3, 2, "chomper")
	var pea_ch: PlantEntity = lawn.get_plant_at(3, 2)
	_check(pea_ch != null and pea_ch.plant_data.id == "pea_chomper", "Peashooter + Chomper must fuse into pea_chomper")
	var z_pea_meal: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 3, 3.2, 1)
	var z_pea_far: ZombieEntity = lawn.spawn_zombie_direct("wall_nut_zombie", 3, 7.5, 1)
	var far_hp_before: float = z_pea_far.current_hp + z_pea_far.armor_hp
	lawn.step_simulation(2.8)
	_check(z_pea_meal.is_dead and pea_ch.is_chewing() and (z_pea_far.current_hp + z_pea_far.armor_hp) < far_hp_before,
		"Pea Chomper must keep spitting Chomper Peas while chewing")

	# 6. Super Chomper (all 3 routes) -> Ultimate Chomper (devours elite Cherry Newspaper whole + Cherry Blast!)
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(4, 2, "peashooter")
	lawn.try_place_or_fuse(4, 2, "wall_nut") # pea_nut
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(4, 2, "chomper") # super_chomper via route 3!
	var sup_ch: PlantEntity = lawn.get_plant_at(4, 2)
	_check(sup_ch != null and sup_ch.plant_data.id == "super_chomper", "Pea-Nut + Chomper must fuse into super_chomper")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(4, 2, "cherry_bomb") # ultimate_chomper!
	var ult_ch: PlantEntity = lawn.get_plant_at(4, 2)
	_check(ult_ch != null and ult_ch.plant_data.id == "ultimate_chomper" and is_equal_approx(ult_ch.max_hp, 8000.0),
		"Super Chomper + Cherry Bomb must fuse into 8,000 HP Tier-3 ultimate_chomper")
	var z_ult_elite: ZombieEntity = lawn.spawn_zombie_direct("cherry_paper_zombie", 4, 3.2, 1)
	lawn.step_simulation(0.65)
	_check(z_ult_elite.is_dead and ult_ch.is_chewing(),
		"Tier-3 Ultimate Chomper must devour elite Cherry Newspaper whole!")

	# 7. Potato Chomper & Cherry Chomper + Iron Pea Zombie (1,350 HP shooter firing 40-dmg iron_zombie_pea!)
	lawn.start_level(8)
	lawn.add_sun(9000)
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(0, 2, "chomper")
	lawn.try_place_or_fuse(0, 2, "potato_mine")
	_check(lawn.get_plant_at(0, 2) != null and lawn.get_plant_at(0, 2).plant_data.id == "potato_chomper",
		"Chomper + Potato Mine must fuse into potato_chomper")
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(1, 2, "chomper")
	lawn.try_place_or_fuse(1, 2, "cherry_bomb")
	var cherry_ch: PlantEntity = lawn.get_plant_at(1, 2)
	_check(cherry_ch != null and cherry_ch.plant_data.id == "cherry_chomper",
		"Chomper + Cherry Bomb must fuse into cherry_chomper")
	var z_cc_meal: ZombieEntity = lawn.spawn_zombie_direct("normal_zombie", 1, 3.2, 1)
	var z_cc_adj: ZombieEntity = lawn.spawn_zombie_direct("cone_zombie", 2, 3.3, 1) # adjacent lane inside 3x3 Cherry Blast!
	lawn.step_simulation(0.65)
	_check(z_cc_meal.is_dead and z_cc_adj.is_dead,
		"Cherry Chomper devour must unleash 3x3 1,800-dmg Cherry Blast killing adjacent lane zombies")

	var iron_z: ZombieEntity = lawn.spawn_zombie_direct("iron_pea_zombie", 4, 7.2, 1)
	lawn._seed_cooldowns.clear()
	lawn.try_place_or_fuse(4, 1, "wall_nut")
	var wn_target: PlantEntity = lawn.get_plant_at(4, 1)
	_check(is_equal_approx(iron_z.max_hp, 1350.0), "Iron Pea Zombie must have authentic 1,350 HP")
	lawn.step_simulation(3.6)
	_check(wn_target.current_hp <= wn_target.max_hp - 40.0,
		"Iron Pea Zombie must shoot 40-dmg iron_zombie_pea down-lane (wall_nut hp=%.1f)" % wn_target.current_hp)
	BlenderAtlasCache.clear_cache()


# ------------------------------------------------------------------------------
# EventBus Signal Listeners & Helpers
# ------------------------------------------------------------------------------

func _connect_bus_listeners(bus: Node) -> void:
	bus.connect(&"plant_fused", _on_plant_fused)
	bus.connect(&"lane_mower_triggered", _on_mower_triggered)
	bus.connect(&"huge_wave_approaching", _on_huge_wave)
	bus.connect(&"final_wave_approaching", _on_final_wave)
	bus.connect(&"level_completed", _on_level_completed)
	bus.connect(&"level_failed", _on_level_failed)
	bus.connect(&"seed_selection_cleared", _on_selection_cleared)
	bus.connect(&"level_intro_stage_changed", _on_intro_stage)
	bus.connect(&"plant_food_changed", _on_plant_food_changed)
	bus.connect(&"plant_food_activated", _on_plant_food_activated)


func _disconnect_bus_listeners(bus: Node) -> void:
	if bus.is_connected(&"plant_fused", _on_plant_fused):
		bus.disconnect(&"plant_fused", _on_plant_fused)
	if bus.is_connected(&"lane_mower_triggered", _on_mower_triggered):
		bus.disconnect(&"lane_mower_triggered", _on_mower_triggered)
	if bus.is_connected(&"huge_wave_approaching", _on_huge_wave):
		bus.disconnect(&"huge_wave_approaching", _on_huge_wave)
	if bus.is_connected(&"final_wave_approaching", _on_final_wave):
		bus.disconnect(&"final_wave_approaching", _on_final_wave)
	if bus.is_connected(&"level_completed", _on_level_completed):
		bus.disconnect(&"level_completed", _on_level_completed)
	if bus.is_connected(&"level_failed", _on_level_failed):
		bus.disconnect(&"level_failed", _on_level_failed)
	if bus.is_connected(&"seed_selection_cleared", _on_selection_cleared):
		bus.disconnect(&"seed_selection_cleared", _on_selection_cleared)
	if bus.is_connected(&"level_intro_stage_changed", _on_intro_stage):
		bus.disconnect(&"level_intro_stage_changed", _on_intro_stage)
	if bus.is_connected(&"plant_food_changed", _on_plant_food_changed):
		bus.disconnect(&"plant_food_changed", _on_plant_food_changed)
	if bus.is_connected(&"plant_food_activated", _on_plant_food_activated):
		bus.disconnect(&"plant_food_activated", _on_plant_food_activated)


func _on_plant_fused(
	_eid: int,
	recipe_id: String,
	_base_id: String,
	_cat_id: String,
	result_id: String,
	_lane: int,
	_col: int
) -> void:
	_fused_events.append({"recipe_id": recipe_id, "result_id": result_id})


func _on_mower_triggered(lane: int) -> void:
	_mower_lanes.append(lane)


func _on_huge_wave(wave_index: int) -> void:
	_huge_waves.append(wave_index)


func _on_final_wave() -> void:
	_final_wave_fired = true


func _on_level_completed(level_number: int, _unlocked: PackedStringArray) -> void:
	_completed_levels.append(level_number)


func _on_level_failed(level_number: int, breached_lane: int) -> void:
	_failed_levels.append({"level": level_number, "lane": breached_lane})


func _on_selection_cleared() -> void:
	_selection_cleared_count += 1


func _on_intro_stage(stage: String) -> void:
	_intro_stages.append(stage)


func _on_plant_food_changed(current_count: int, max_count: int) -> void:
	_plant_food_events.append({"current": current_count, "max": max_count})


func _on_plant_food_activated(_eid: int, plant_id: String, _lane: int, _col: int) -> void:
	_plant_food_activated_ids.append(plant_id)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _finish() -> void:
	for failure: String in _failures:
		push_error("FAIL: %s" % failure)
	print("PvZ Fusion Gameplay Suite: %d checks, %d failures" % [_checks, _failures.size()])
	quit(0 if _failures.is_empty() else 1)
