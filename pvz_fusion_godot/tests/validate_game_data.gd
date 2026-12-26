extends SceneTree

## Lightweight non-gameplay headless validation script for Phase 1 data & schemas.
## Run after initial editor/headless import via:
##   godot --headless --path pvz_fusion_godot --import
##   godot --headless --path pvz_fusion_godot --script res://tests/validate_game_data.gd

const REGISTRY_SCRIPT: GDScript = preload("res://scripts/autoload/fusion_registry.gd")
const EVENT_BUS_SCRIPT: GDScript = preload("res://scripts/autoload/event_bus.gd")
const ROUNDTRIP_TRES_PATH: String = "user://phase1_catalog_roundtrip.tres"


func _initialize() -> void:
	var failures: Array[String] = []
	print("=== PvZ Fusion Phase 1 Data Validation ===")

	var bus_raw: Variant = EVENT_BUS_SCRIPT.new()
	var reg_raw: Variant = REGISTRY_SCRIPT.new()
	if not (bus_raw is Node) or not (reg_raw is Node):
		push_error("Failed to instantiate EventBus or FusionRegistry scripts.")
		quit(1)
		return

	var bus: Node = bus_raw as Node
	var registry: Node = reg_raw as Node
	registry.call(&"set_event_bus", bus)

	# 1. Load & validate master game_data.json
	var load_result: DataValidationResult = GameDataLoader.load_from_json_file("res://data/game_data.json")
	if not load_result.is_valid():
		failures.append("Master game_data.json failed validation: " + "; ".join(PackedStringArray(load_result.errors)))
	else:
		print("[PASS] Loaded res://data/game_data.json (%d warnings)" % load_result.warnings.size())

	# 2. Transactional load into FusionRegistry
	var reg_result_raw: Variant = registry.call(&"load_from_json", "res://data/game_data.json")
	if not (reg_result_raw is DataValidationResult) or not (reg_result_raw as DataValidationResult).is_valid():
		failures.append("FusionRegistry.load_from_json failed.")
	else:
		var cat: GameCatalog = load_result.catalog
		var base_count: int = 0
		for plant: PlantData in cat.plants:
			if not plant.is_hybrid and plant.tier == 0:
				base_count += 1
		if base_count < 5:
			failures.append("Expected >= 5 base plants, found %d." % base_count)
		if cat.recipes.size() < 24:
			failures.append("Expected >= 24 fusion recipes, found %d." % cat.recipes.size())
		if cat.zombies.size() < 8:
			failures.append("Expected >= 8 zombies (including hybrids), found %d." % cat.zombies.size())
		if cat.levels.size() < 5:
			failures.append("Expected >= 5 Adventure levels, found %d." % cat.levels.size())
		else:
			_verify_adventure_levels_1_to_5(registry, failures)

		# Verify O(1) fusion lookups (forward + symmetric reverse)
		for recipe: FusionRecipe in cat.recipes:
			var forward_raw: Variant = registry.call(&"find_fusion", recipe.base_plant_id, recipe.catalyst_plant_id)
			if not (forward_raw is FusionRecipe) or (forward_raw as FusionRecipe).id != recipe.id:
				failures.append("Forward fusion lookup mismatch for %s." % recipe.id)
			if recipe.is_symmetric:
				var reverse_raw: Variant = registry.call(&"find_fusion", recipe.catalyst_plant_id, recipe.base_plant_id)
				if not (reverse_raw is FusionRecipe) or (reverse_raw as FusionRecipe).id != recipe.id:
					failures.append("Symmetric reverse lookup mismatch for %s." % recipe.id)

		# Verify HP inheritance modes + NaN guards
		_test_hp_inheritance(registry, failures)

		# Verify deep .tres round-trip serialization (including nested waves, spawns, params)
		var save_err: Error = GameDataLoader.save_catalog_tres(cat, ROUNDTRIP_TRES_PATH)
		if save_err != OK:
			failures.append("Failed to save .tres round-trip catalog (err %d)." % save_err)
		else:
			var reload_res: DataValidationResult = GameDataLoader.load_catalog_tres(ROUNDTRIP_TRES_PATH)
			if not reload_res.is_valid():
				failures.append(".tres reload failed validation: " + "; ".join(PackedStringArray(reload_res.errors)))
			else:
				_verify_deep_tres_parity(cat, reload_res.catalog, failures)

		# Verify Almanac discovery JSON stringify/parse round-trip + transactional error preservation
		if not cat.recipes.is_empty():
			_test_almanac_roundtrip(registry, cat.recipes[0], failures)

		# Verify failed reload preserves previously committed catalog transactionally
		var bad_json: String = '{"schema_version": 1, "projectiles": [], "plants": [], "recipes": [{"id": "bad", "base_plant_id": "missing", "catalyst_plant_id": "missing2", "result_plant_id": "missing3", "hp_inheritance_mode": "NOT_A_MODE", "vfx_scene": ""}], "zombies": [], "levels": []}'
		var bad_reg_raw: Variant = registry.call(&"load_from_json_string", bad_json, "<negative_reload>")
		if not (bad_reg_raw is DataValidationResult) or (bad_reg_raw as DataValidationResult).is_valid():
			failures.append("Malformed JSON reload should have failed.")
		else:
			var preserved_raw: Variant = registry.call(&"get_plant", "peashooter")
			if not (preserved_raw is PlantData) or (preserved_raw as PlantData).id != "peashooter":
				failures.append("Failed reload corrupted previously committed catalog.")
			else:
				print("[PASS] Transactional reload preserved prior catalog on malformed input.")

	# 3. Directed (is_symmetric = false) fusion lookup test on isolated registry instance
	_test_directed_recipe(failures)
	_test_resource_validation(failures)

	registry.free()
	bus.free()

	if failures.is_empty():
		print("=== ALL PHASE 1 DATA VALIDATION CHECKS PASSED ===")
		quit(0)
	else:
		for msg: String in failures:
			push_error("[FAIL] " + msg)
		quit(1)


func _verify_deep_tres_parity(original: GameCatalog, reloaded: GameCatalog, failures: Array[String]) -> void:
	if (
		reloaded.plants.is_empty()
		or reloaded.plants.size() != original.plants.size()
		or reloaded.recipes.size() != original.recipes.size()
		or reloaded.projectiles.size() != original.projectiles.size()
		or reloaded.zombies.size() != original.zombies.size()
	):
		failures.append(".tres reload entity counts mismatched JSON catalog.")
		return
	if reloaded.levels.size() != original.levels.size() or reloaded.levels.is_empty():
		failures.append(".tres reload levels count mismatched.")
		return
	var lv0: LevelData = reloaded.levels[0]
	if lv0.spawn_timeline.size() != original.levels[0].spawn_timeline.size():
		failures.append(".tres reload lost nested WaveData entries.")
		return
	var last_wave: WaveData = lv0.spawn_timeline[lv0.spawn_timeline.size() - 1]
	if not last_wave.is_flag_wave or last_wave.spawns.is_empty() or last_wave.spawns[0].zombie_id != "flag_zombie":
		failures.append(".tres reload corrupted nested flag wave SpawnEntry fields.")
		return
	var orig_pea: PlantData = original.plants[0]
	var reload_pea: PlantData = reloaded.plants[0]
	if reload_pea.behavior_params != orig_pea.behavior_params:
		failures.append(".tres reload corrupted PlantData.behavior_params.")
		return
	if reloaded.zombies.is_empty() or reloaded.zombies[0].limb_drop_thresholds != original.zombies[0].limb_drop_thresholds:
		failures.append(".tres reload corrupted ZombieData.limb_drop_thresholds.")
		return
	print("[PASS] Deep .tres catalog round-trip verified (plants, params, zombies, waves, spawns).")


func _test_almanac_roundtrip(registry: Node, sample_recipe: FusionRecipe, failures: Array[String]) -> void:
	var discovered_raw: Variant = registry.call(&"mark_fusion_discovered", sample_recipe.id)
	if not (discovered_raw is bool) or not (discovered_raw as bool):
		failures.append("mark_fusion_discovered failed for '%s'." % sample_recipe.id)
		return
	var saved_raw: Variant = registry.call(&"serialize_almanac_state")
	if not (saved_raw is Dictionary):
		failures.append("serialize_almanac_state did not return Dictionary.")
		return
	var json_str: String = JSON.stringify(saved_raw as Dictionary)
	var reparsed_raw: Variant = JSON.parse_string(json_str)
	if not (reparsed_raw is Dictionary):
		failures.append("JSON.parse_string failed on serialized Almanac state.")
		return

	# Require restore to infer the result from the recipe alone.
	reparsed_raw["discovered_plants"] = []
	registry.call(&"reset_almanac_state")
	var issues_raw: Variant = registry.call(&"deserialize_almanac_state", reparsed_raw as Dictionary)
	if not (issues_raw is Array) or not (issues_raw as Array).is_empty():
		failures.append("deserialize_almanac_state reported unexpected issues on JSON round-trip.")
		return
	var still_disc_raw: Variant = registry.call(&"is_fusion_discovered", sample_recipe.id)
	var plant_disc_raw: Variant = registry.call(&"is_entity_discovered", "plant", sample_recipe.result_plant_id)
	if not (still_disc_raw is bool) or not (still_disc_raw as bool):
		failures.append("Almanac fusion discovery did not survive JSON round-trip.")
		return
	if not (plant_disc_raw is bool) or not (plant_disc_raw as bool):
		failures.append("Almanac result plant discovery was not restored from recipe.")
		return

	# Transactional guard: structurally invalid save must not wipe existing discovery state
	var bad_save: Dictionary = {
		"schema_version": 1,
		"discovered_fusions": "not_an_array",
		"discovered_plants": [],
		"discovered_zombies": [],
	}
	var bad_issues_raw: Variant = registry.call(&"deserialize_almanac_state", bad_save)
	var preserved_disc_raw: Variant = registry.call(&"is_fusion_discovered", sample_recipe.id)
	var trunc_save: Dictionary = { "schema_version": 1 }
	var trunc_issues_raw: Variant = registry.call(&"deserialize_almanac_state", trunc_save)
	var preserved_after_trunc: Variant = registry.call(&"is_fusion_discovered", sample_recipe.id)
	if not (bad_issues_raw is Array) or (bad_issues_raw as Array).is_empty():
		failures.append("Malformed Almanac save did not report structural error.")
	elif not (preserved_disc_raw is bool) or not (preserved_disc_raw as bool):
		failures.append("Malformed Almanac save wiped prior discovery state.")
	elif not (trunc_issues_raw is Array) or (trunc_issues_raw as Array).is_empty():
		failures.append("Truncated Almanac save did not report missing required keys.")
	elif not (preserved_after_trunc is bool) or not (preserved_after_trunc as bool):
		failures.append("Truncated Almanac save wiped prior discovery state.")
	else:
		print("[PASS] Almanac JSON round-trip and transactional preservation verified.")


func _test_directed_recipe(failures: Array[String]) -> void:
	var directed_json: String = '{"schema_version":1,"projectiles":[],"plants":[{"id":"wall_nut","display_name":"Wall-nut","sun_cost":50,"cooldown":30.0,"max_hp":4000.0,"attack_rate":0.0,"projectile_id":"","tier":0,"behaviors":["defensive_wall"]},{"id":"tall_nut","display_name":"Tall-nut","sun_cost":125,"cooldown":30.0,"max_hp":8000.0,"attack_rate":0.0,"projectile_id":"","tier":1,"behaviors":["defensive_wall"]}],"recipes":[{"id":"recipe_wall_to_tall","base_plant_id":"wall_nut","catalyst_plant_id":"tall_nut","result_plant_id":"tall_nut","hp_inheritance_mode":"FULL_HEAL","vfx_scene":"","is_symmetric":false}],"zombies":[],"levels":[]}'
	var isolated_raw: Variant = REGISTRY_SCRIPT.new()
	if not (isolated_raw is Node):
		failures.append("Failed to allocate isolated FusionRegistry for directed recipe test.")
		return
	var isolated: Node = isolated_raw as Node
	var res_raw: Variant = isolated.call(&"load_from_json_string", directed_json, "<directed_test>")
	if not (res_raw is DataValidationResult) or not (res_raw as DataValidationResult).is_valid():
		failures.append("Directed recipe fixture failed validation.")
	else:
		var fwd_raw: Variant = isolated.call(&"find_fusion", "wall_nut", "tall_nut")
		var rev_raw: Variant = isolated.call(&"find_fusion", "tall_nut", "wall_nut")
		var can_fwd: Variant = isolated.call(&"can_fuse", "wall_nut", "tall_nut")
		var can_rev: Variant = isolated.call(&"can_fuse", "tall_nut", "wall_nut")
		if not (fwd_raw is FusionRecipe) or (fwd_raw as FusionRecipe).id != "recipe_wall_to_tall":
			failures.append("Directed forward lookup failed.")
		elif rev_raw != null or (can_rev is bool and (can_rev as bool)):
			failures.append("Directed reverse lookup erroneously matched.")
		elif not (can_fwd is bool) or not (can_fwd as bool):
			failures.append("Directed can_fuse forward returned false.")
		else:
			print("[PASS] Directed (is_symmetric=false) recipe lookup verified.")
		_test_reload_state(isolated, directed_json, failures)
	isolated.free()


func _test_reload_state(registry: Node, fixture: String, failures: Array[String]) -> void:
	registry.call(&"mark_fusion_discovered", "recipe_wall_to_tall")
	var before: Dictionary = registry.call(&"serialize_almanac_state")
	var catalog: GameCatalog = registry.call(&"get_catalog")
	var malformed: Dictionary = before.duplicate(true)
	malformed["discovered_fusions"] = []
	malformed["discovered_zombies"] = [null]
	var issues: Array = registry.call(&"deserialize_almanac_state", malformed)
	if issues.is_empty() or registry.call(&"serialize_almanac_state") != before:
		failures.append("Invalid late Almanac entry caused a partial restore.")
	for bad: String in [
		"{", "[]",
		fixture.replace('"sun_cost":50', '"sun_cost":50.5'),
		fixture.replace('"sun_cost":50', '"sun_cost":100001'),
		fixture.replace('"cooldown":30.0', '"cooldown":10001'),
		fixture.replace('"defensive_wall"', 'null'),
	]:
		var rejected: DataValidationResult = registry.call(&"load_from_json_string", bad)
		if rejected.is_valid() or registry.call(&"get_last_validation") != rejected:
			failures.append("Malformed reload did not return and retain a validation failure.")
		if (
			registry.call(&"get_catalog") != catalog
			or registry.call(&"find_fusion", "wall_nut", "tall_nut") != catalog.recipes[0]
			or registry.call(&"serialize_almanac_state") != before
		):
			failures.append("Failed reload changed the catalog, fusion index or Almanac.")

	var pending: Node = REGISTRY_SCRIPT.new()
	before["discovered_zombies"] = ["retired"]
	pending.call(&"deserialize_almanac_state", before)
	var replacement: String = fixture.replace("tall_nut", "replacement")
	for target: Node in [registry, pending]:
		var loaded: DataValidationResult = target.call(&"load_from_json_string", replacement)
		var state: Dictionary = target.call(&"serialize_almanac_state")
		if (
			not loaded.is_valid()
			or state["discovered_fusions"] != ["recipe_wall_to_tall"]
			or state["discovered_plants"] != ["replacement"]
			or state["discovered_zombies"] != []
		):
			failures.append("Catalog commit failed to reconcile retired IDs and the updated result plant.")
		loaded = target.call(&"load_from_json_string", replacement.replace("recipe_wall_to_tall", "new_recipe"))
		if not loaded.is_valid() or target.call(&"get_discovered_fusion_ids") != []:
			failures.append("Catalog reload retained a retired fusion ID.")
	pending.free()


func _test_resource_validation(failures: Array[String]) -> void:
	var catalog: GameCatalog = GameCatalog.new()
	var projectile: ProjectileData = ProjectileData.new()
	projectile.id = "test"
	projectile.display_name = " "
	projectile.speed_cells_per_sec = 0.0005
	projectile.max_hits = 1001
	catalog.projectiles.append(projectile)
	var result: DataValidationResult = GameDataLoader.validate_catalog(catalog)
	for field: String in ["display_name", "speed_cells_per_sec", "max_hits"]:
		if not "\n".join(result.errors).contains("projectiles[0]." + field + ":"):
			failures.append("Resource validation missed invalid projectile " + field)
	projectile.display_name = "Test"
	projectile.speed_cells_per_sec = 0.001
	projectile.max_hits = 1000
	if not GameDataLoader.validate_catalog(catalog).is_valid():
		failures.append("Resource validation rejected inclusive projectile bounds.")


func _test_hp_inheritance(registry: Node, failures: Array[String]) -> void:
	var start_failures: int = failures.size()
	var recipe: FusionRecipe = FusionRecipe.new()
	recipe.hp_inheritance_mode = FusionRecipe.HpInheritanceMode.FULL_HEAL
	var hp_full: Variant = registry.call(&"compute_inherited_hp", recipe, 100.0, 300.0, 4000.0, 4000.0)
	if not (hp_full is float) or not is_equal_approx(hp_full as float, 4000.0):
		failures.append("FULL_HEAL expected 4000.0, got %s." % str(hp_full))

	recipe.hp_inheritance_mode = FusionRecipe.HpInheritanceMode.PRESERVE_RATIO
	var hp_ratio: Variant = registry.call(&"compute_inherited_hp", recipe, 150.0, 300.0, 4000.0, 4000.0)
	if not (hp_ratio is float) or not is_equal_approx(hp_ratio as float, 2000.0):
		failures.append("PRESERVE_RATIO expected 2000.0, got %s." % str(hp_ratio))

	recipe.hp_inheritance_mode = FusionRecipe.HpInheritanceMode.ADDITIVE_DELTA
	var hp_delta: Variant = registry.call(&"compute_inherited_hp", recipe, 200.0, 300.0, 4000.0, 4000.0)
	if not (hp_delta is float) or not is_equal_approx(hp_delta as float, 3900.0):
		failures.append("ADDITIVE_DELTA expected 3900.0, got %s." % str(hp_delta))

	recipe.hp_inheritance_mode = FusionRecipe.HpInheritanceMode.PRESERVE_FLAT
	var hp_flat: Variant = registry.call(&"compute_inherited_hp", recipe, 200.0, 300.0, 4000.0, 4000.0)
	if not (hp_flat is float) or not is_equal_approx(hp_flat as float, 200.0):
		failures.append("PRESERVE_FLAT expected 200.0, got %s." % str(hp_flat))

	recipe.hp_inheritance_mode = FusionRecipe.HpInheritanceMode.ADDITIVE_CATALYST
	var hp_cat: Variant = registry.call(&"compute_inherited_hp", recipe, 200.0, 300.0, 4300.0, 4000.0)
	if not (hp_cat is float) or not is_equal_approx(hp_cat as float, 4200.0):
		failures.append("ADDITIVE_CATALYST expected 4200.0, got %s." % str(hp_cat))

	# Guard tests: NaN inputs & sub-1.0 result_max_hp
	var hp_nan: Variant = registry.call(&"compute_inherited_hp", recipe, NAN, 300.0, 4000.0, 4000.0)
	if not (hp_nan is float) or not is_finite(hp_nan as float):
		failures.append("compute_inherited_hp did not sanitize NaN existing_current_hp.")
	var hp_nan_max: Variant = registry.call(&"compute_inherited_hp", recipe, 100.0, 300.0, NAN, 4000.0)
	if not (hp_nan_max is float) or not is_equal_approx(hp_nan_max as float, 0.0):
		failures.append("compute_inherited_hp did not reject NaN result_max_hp.")
	recipe.hp_inheritance_mode = FusionRecipe.HpInheritanceMode.PRESERVE_FLAT
	var hp_sub1: Variant = registry.call(&"compute_inherited_hp", recipe, 0.1, 1.0, 0.5, 0.0)
	if not (hp_sub1 is float) or not is_equal_approx(hp_sub1 as float, 0.5):
		failures.append("compute_inherited_hp sub-1.0 clamp expected 0.5, got %s." % str(hp_sub1))

	if failures.size() == start_failures:
		print("[PASS] Deterministic HP inheritance modes, NaN guards, and sub-1.0 clamp verified.")


func _verify_adventure_levels_1_to_5(registry: Node, failures: Array[String]) -> void:
	var start_failures: int = failures.size()
	var expected_waves: Array[int] = [10, 10, 10, 20, 20]
	for idx: int in range(expected_waves.size()):
		var lv_num: int = idx + 1
		var lv_raw: Variant = registry.call(&"get_level", lv_num)
		if not (lv_raw is LevelData):
			failures.append("Missing Level %d in FusionRegistry." % lv_num)
			continue
		var lv: LevelData = lv_raw as LevelData
		if lv.starting_sun != 500:
			failures.append("Level %d expected starting_sun=500, got %d." % [lv_num, lv.starting_sun])
		if lv.wave_count != expected_waves[idx] or lv.spawn_timeline.size() != expected_waves[idx]:
			failures.append("Level %d expected %d waves, got %d." % [lv_num, expected_waves[idx], lv.wave_count])
		for wave: WaveData in lv.spawn_timeline:
			var count: int = wave.get_total_zombie_count()
			if count > 50:
				failures.append("Level %d wave %d exceeds 50 zombie cap (%d)." % [lv_num, wave.wave_index, count])
			var expected_flag: bool = (wave.wave_index % 10 == 0)
			if wave.is_flag_wave != expected_flag:
				failures.append("Level %d wave %d is_flag_wave mismatch." % [lv_num, wave.wave_index])
			if (wave.wave_index + 1) % 10 == 0 and not is_equal_approx(wave.hp_advance_threshold, 0.0):
				failures.append("Level %d pre-huge wave %d expected hp_advance_threshold=0.0." % [lv_num, wave.wave_index])

	var required_hybrids: PackedStringArray = ["peashooter_zombie", "wall_nut_zombie", "cherry_nut_zombie"]
	for i: int in range(required_hybrids.size()):
		var zid: String = required_hybrids[i]
		var z_raw: Variant = registry.call(&"get_zombie", zid)
		if not (z_raw is ZombieData) or not (z_raw as ZombieData).is_hybrid:
			failures.append("Missing or non-hybrid zombie '%s'." % zid)

	var cn_raw: Variant = registry.call(&"get_zombie", "cherry_nut_zombie")
	if cn_raw is ZombieData:
		var mult_raw: Variant = (cn_raw as ZombieData).get_ability_param("armor_absorb", "cherry_damage_mult", 1.0)
		if not (mult_raw is float) or not is_equal_approx(mult_raw as float, 0.5):
			failures.append("cherry_nut_zombie expected cherry_damage_mult=0.5, got %s." % str(mult_raw))

	if failures.size() == start_failures:
		print("[PASS] Adventure Levels 1-5 (10/10/10/20/20 waves) and all 8 zombies verified.")
