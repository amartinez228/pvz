extends Node

## Autoload service owning the validated immutable GameCatalog, O(1) fusion/entity
## lookup tables, deterministic HP inheritance calculation, and Fusion Almanac
## discovery progress state.
##
## NOTE: Intentionally omits `class_name FusionRegistry` to avoid Godot 4 autoload
## identifier shadowing.

const DEFAULT_DATA_PATH: String = "res://data/game_data.json"
const ALMANAC_SAVE_SCHEMA_VERSION: int = 1

var _catalog: GameCatalog = null
var _last_validation: DataValidationResult = null
var _event_bus_override: Node = null

# O(1) lookup tables rebuilt transactionally on successful load.
# Kept as plain Dictionary (not 4.4-only Dictionary[K, V]) for Godot 4.3 & 4.4 compatibility.
var _plants_by_id: Dictionary = {}
var _projectiles_by_id: Dictionary = {}
var _zombies_by_id: Dictionary = {}
var _levels_by_number: Dictionary = {}
var _levels_by_id: Dictionary = {}
var _recipes_by_id: Dictionary = {}
var _fusion_pair_index: Dictionary = {}
var _recipes_by_plant: Dictionary = {}

# Player Almanac discovery state (kept strictly outside immutable catalog resources).
var _discovered_fusions: Dictionary = {}
var _discovered_plants: Dictionary = {}
var _discovered_zombies: Dictionary = {}


func _ready() -> void:
	if _catalog == null:
		var res: DataValidationResult = load_from_json(DEFAULT_DATA_PATH)
		if not res.is_valid():
			push_error("FusionRegistry failed to load '%s': %s" % [DEFAULT_DATA_PATH, "; ".join(PackedStringArray(res.errors))])


## Allows unit tests or custom bootstraps to inject a specific EventBus node.
func set_event_bus(bus: Node) -> void:
	_event_bus_override = bus


## Transactionally loads and validates game_data.json.
## On error, preserves the previously committed catalog untouched.
func load_from_json(json_path: String = DEFAULT_DATA_PATH) -> DataValidationResult:
	var result: DataValidationResult = GameDataLoader.load_from_json_file(json_path)
	return _commit_validation_result(result)


## Transactionally loads and validates an in-memory JSON string.
func load_from_json_string(json_text: String, source_label: String = "<memory>") -> DataValidationResult:
	var result: DataValidationResult = GameDataLoader.load_from_json_string(json_text, source_label)
	return _commit_validation_result(result)


## Transactionally loads and validates a previously exported GameCatalog .tres resource.
func load_from_tres(tres_path: String) -> DataValidationResult:
	var result: DataValidationResult = GameDataLoader.load_catalog_tres(tres_path)
	return _commit_validation_result(result)


## Exports the currently loaded validated catalog as a single .tres resource snapshot.
func save_to_tres(tres_path: String) -> Error:
	if _catalog == null:
		return ERR_UNCONFIGURED
	return GameDataLoader.save_catalog_tres(_catalog, tres_path)


func is_loaded() -> bool:
	return _catalog != null


## Returns the currently committed immutable GameCatalog, or null if unloaded.
## READ-ONLY CONTRACT: Callers must never mutate the returned catalog or any
## nested Resource inside its arrays; runtime state belongs outside the catalog.
func get_catalog() -> GameCatalog:
	return _catalog


func get_last_validation() -> DataValidationResult:
	return _last_validation


# ------------------------------------------------------------------------------
# O(1) Catalog Lookups (Immutable Resource Definitions)
# ------------------------------------------------------------------------------

func get_plant(plant_id: String) -> PlantData:
	var value: Variant = _plants_by_id.get(plant_id, null)
	if value is PlantData:
		return value as PlantData
	return null


func has_plant(plant_id: String) -> bool:
	return _plants_by_id.has(plant_id)


func get_all_plants() -> Array[PlantData]:
	var out: Array[PlantData] = []
	if _catalog == null:
		return out
	for plant: PlantData in _catalog.plants:
		out.append(plant)
	return out


func get_base_plants() -> Array[PlantData]:
	var out: Array[PlantData] = []
	if _catalog == null:
		return out
	for plant: PlantData in _catalog.plants:
		if not plant.is_hybrid and plant.tier == 0:
			out.append(plant)
	return out


func get_hybrid_plants() -> Array[PlantData]:
	var out: Array[PlantData] = []
	if _catalog == null:
		return out
	for plant: PlantData in _catalog.plants:
		if plant.is_hybrid or plant.tier > 0:
			out.append(plant)
	return out


func get_projectile(projectile_id: String) -> ProjectileData:
	var value: Variant = _projectiles_by_id.get(projectile_id, null)
	if value is ProjectileData:
		return value as ProjectileData
	return null


func get_zombie(zombie_id: String) -> ZombieData:
	var value: Variant = _zombies_by_id.get(zombie_id, null)
	if value is ZombieData:
		return value as ZombieData
	return null


func get_all_zombies() -> Array[ZombieData]:
	var out: Array[ZombieData] = []
	if _catalog == null:
		return out
	for zombie: ZombieData in _catalog.zombies:
		out.append(zombie)
	return out


func get_level(level_number: int) -> LevelData:
	var value: Variant = _levels_by_number.get(level_number, null)
	if value is LevelData:
		return value as LevelData
	return null


func get_level_by_id(level_id: String) -> LevelData:
	var value: Variant = _levels_by_id.get(level_id, null)
	if value is LevelData:
		return value as LevelData
	return null


func get_all_levels() -> Array[LevelData]:
	var out: Array[LevelData] = []
	if _catalog == null:
		return out
	for level: LevelData in _catalog.levels:
		out.append(level)
	return out


# ------------------------------------------------------------------------------
# O(1) Fusion Resolution & Deterministic HP Inheritance
# ------------------------------------------------------------------------------

## O(1) lookup returning the matching FusionRecipe for (base_id, catalyst_id), or null if none exists.
## Symmetric recipes are pre-indexed in both directions during catalog indexing.
func find_fusion(base_id: String, catalyst_id: String) -> FusionRecipe:
	var key: String = _make_pair_key(base_id, catalyst_id)
	var value: Variant = _fusion_pair_index.get(key, null)
	if value is FusionRecipe:
		return value as FusionRecipe
	return null


## Returns true iff a FusionRecipe exists for (base_id, catalyst_id).
## NOTE: Checks recipe existence ONLY. Contextual rules (unlock state, sun cost,
## cooldown, tile eligibility, alive plant state) belong to the Phase 2 placement controller.
func can_fuse(base_id: String, catalyst_id: String) -> bool:
	return _fusion_pair_index.has(_make_pair_key(base_id, catalyst_id))


func get_recipe_by_id(recipe_id: String) -> FusionRecipe:
	var value: Variant = _recipes_by_id.get(recipe_id, null)
	if value is FusionRecipe:
		return value as FusionRecipe
	return null


func get_all_recipes() -> Array[FusionRecipe]:
	var out: Array[FusionRecipe] = []
	if _catalog == null:
		return out
	for recipe: FusionRecipe in _catalog.recipes:
		out.append(recipe)
	return out


## Returns a fresh deduplicated list of all FusionRecipes referencing plant_id
## (as base_plant_id, catalyst_plant_id, or result_plant_id).
func get_recipes_for_plant(plant_id: String) -> Array[FusionRecipe]:
	var out: Array[FusionRecipe] = []
	var raw_list: Variant = _recipes_by_plant.get(plant_id, null)
	if raw_list is Array:
		var list: Array = raw_list
		for i: int in range(list.size()):
			var item: Variant = list[i]
			if item is FusionRecipe:
				out.append(item as FusionRecipe)
	return out


## Returns all FusionRecipes that produce result_plant_id.
func get_recipes_producing(result_plant_id: String) -> Array[FusionRecipe]:
	var out: Array[FusionRecipe] = []
	if _catalog == null:
		return out
	for recipe: FusionRecipe in _catalog.recipes:
		if recipe.result_plant_id == result_plant_id:
			out.append(recipe)
	return out


## Computes the resulting fused plant's initial current HP according to recipe.hp_inheritance_mode.
##
## Ownership contract (symmetric & directional):
## - existing_current_hp / existing_max_hp always belong to the plant currently occupying the tile.
## - catalyst_max_hp belongs to the newly placed card triggering the fusion.
## - recipe.fusion_bonus_hp is added after the inheritance mode formula.
## - Non-finite result_max_hp or result_max_hp <= 0.0 returns 0.0; other non-finite
##   inputs sanitize safely to 0.0.
## - Final HP is clamped to [min(1.0, result_max_hp), result_max_hp] (never overheals).
func compute_inherited_hp(
	recipe: FusionRecipe,
	existing_current_hp: float,
	existing_max_hp: float,
	result_max_hp: float,
	catalyst_max_hp: float = 0.0
) -> float:
	if recipe == null or not is_finite(result_max_hp) or result_max_hp <= 0.0:
		return 0.0

	var safe_existing_hp: float = 0.0
	if is_finite(existing_current_hp):
		safe_existing_hp = maxf(existing_current_hp, 0.0)
	var safe_existing_max: float = 0.0
	if is_finite(existing_max_hp):
		safe_existing_max = maxf(existing_max_hp, 0.0)
	var safe_catalyst_max: float = 0.0
	if is_finite(catalyst_max_hp):
		safe_catalyst_max = maxf(catalyst_max_hp, 0.0)
	var safe_bonus: float = 0.0
	if is_finite(recipe.fusion_bonus_hp):
		safe_bonus = maxf(recipe.fusion_bonus_hp, 0.0)

	var computed: float = result_max_hp

	match recipe.hp_inheritance_mode:
		FusionRecipe.HpInheritanceMode.FULL_HEAL:
			computed = result_max_hp
		FusionRecipe.HpInheritanceMode.PRESERVE_RATIO:
			var ratio: float = 1.0
			if safe_existing_max > 0.0:
				ratio = clampf(safe_existing_hp / safe_existing_max, 0.0, 1.0)
			computed = ratio * result_max_hp
		FusionRecipe.HpInheritanceMode.ADDITIVE_DELTA:
			computed = safe_existing_hp + (result_max_hp - safe_existing_max)
		FusionRecipe.HpInheritanceMode.PRESERVE_FLAT:
			computed = safe_existing_hp
		FusionRecipe.HpInheritanceMode.ADDITIVE_CATALYST:
			computed = safe_existing_hp + safe_catalyst_max

	computed += safe_bonus
	var min_hp: float = minf(1.0, result_max_hp)
	return clampf(computed, min_hp, result_max_hp)


# ------------------------------------------------------------------------------
# Fusion Almanac Discovery State & Serialization Hooks
# ------------------------------------------------------------------------------

## Marks a recipe discovered; returns true if newly discovered and notifies EventBus.
func mark_fusion_discovered(recipe_id: String) -> bool:
	var recipe: FusionRecipe = get_recipe_by_id(recipe_id)
	if recipe == null:
		return false
	if _discovered_fusions.has(recipe_id):
		return false
	_discovered_fusions[recipe_id] = true
	_discovered_plants[recipe.result_plant_id] = true
	_emit_bus_signal(&"fusion_discovered", [recipe.id, recipe.result_plant_id])
	return true


func is_fusion_discovered(recipe_id: String) -> bool:
	return _discovered_fusions.has(recipe_id)


func get_discovered_fusion_ids() -> Array[String]:
	var out: Array[String] = []
	var keys: Array = _discovered_fusions.keys()
	for i: int in range(keys.size()):
		var k: Variant = keys[i]
		if k is String:
			out.append(k as String)
	out.sort()
	return out


## Marks a plant or zombie discovered in the Almanac ("plant" or "zombie").
func mark_entity_discovered(category: String, entity_id: String) -> bool:
	if category == "plant":
		if not _plants_by_id.has(entity_id) or _discovered_plants.has(entity_id):
			return false
		_discovered_plants[entity_id] = true
		_emit_bus_signal(&"entity_discovered", [category, entity_id])
		return true
	if category == "zombie":
		if not _zombies_by_id.has(entity_id) or _discovered_zombies.has(entity_id):
			return false
		_discovered_zombies[entity_id] = true
		_emit_bus_signal(&"entity_discovered", [category, entity_id])
		return true
	return false


func is_entity_discovered(category: String, entity_id: String) -> bool:
	if category == "plant":
		return _discovered_plants.has(entity_id)
	if category == "zombie":
		return _discovered_zombies.has(entity_id)
	return false


func get_almanac_completion_ratio() -> float:
	if _catalog == null or _catalog.recipes.is_empty():
		return 0.0
	var discovered_valid: int = 0
	for recipe: FusionRecipe in _catalog.recipes:
		if _discovered_fusions.has(recipe.id):
			discovered_valid += 1
	return float(discovered_valid) / float(_catalog.recipes.size())


func serialize_almanac_state() -> Dictionary:
	return {
		"schema_version": ALMANAC_SAVE_SCHEMA_VERSION,
		"discovered_fusions": get_discovered_fusion_ids(),
		"discovered_plants": _sorted_dict_keys(_discovered_plants),
		"discovered_zombies": _sorted_dict_keys(_discovered_zombies),
	}


## Transactionally restores Almanac discovery state from a saved Dictionary.
## Structural errors (wrong schema_version, non-Array list fields, non-String entries)
## leave the existing discovery state completely untouched.
## Unknown retired IDs (when a catalog is loaded) are skipped and reported in the returned array.
func deserialize_almanac_state(state: Dictionary) -> Array[String]:
	var issues: Array[String] = []
	var ver_raw: Variant = state.get("schema_version", null)
	var ver: int = -1
	if ver_raw is int:
		ver = ver_raw
	elif ver_raw is float:
		var fv: float = ver_raw
		if is_finite(fv) and floorf(fv) == fv:
			ver = int(fv)
	if ver != ALMANAC_SAVE_SCHEMA_VERSION:
		issues.append("Unsupported almanac save schema_version: %s" % str(ver_raw))
		return issues

	var required_keys: PackedStringArray = PackedStringArray([
		"discovered_fusions",
		"discovered_plants",
		"discovered_zombies",
	])
	var missing_required: bool = false
	for i: int in range(required_keys.size()):
		var req_key: String = required_keys[i]
		if not state.has(req_key):
			issues.append("Missing required Almanac save field '%s'." % req_key)
			missing_required = true
	if missing_required:
		return issues

	var next_fusions: Dictionary = {}
	var next_plants: Dictionary = {}
	var next_zombies: Dictionary = {}
	var has_catalog: bool = _catalog != null

	var ok_fusions: bool = _ingest_id_list(
		state.get("discovered_fusions", null),
		_recipes_by_id,
		has_catalog,
		next_fusions,
		"discovered_fusions",
		issues
	)
	var ok_plants: bool = _ingest_id_list(
		state.get("discovered_plants", null),
		_plants_by_id,
		has_catalog,
		next_plants,
		"discovered_plants",
		issues
	)
	var ok_zombies: bool = _ingest_id_list(
		state.get("discovered_zombies", null),
		_zombies_by_id,
		has_catalog,
		next_zombies,
		"discovered_zombies",
		issues
	)

	if not (ok_fusions and ok_plants and ok_zombies):
		return issues

	# Mirror mark_fusion_discovered() invariant: every discovered recipe also marks its result plant.
	var fusion_keys: Array = next_fusions.keys()
	for i: int in range(fusion_keys.size()):
		var k: Variant = fusion_keys[i]
		if k is String:
			var recipe: FusionRecipe = get_recipe_by_id(k as String)
			if recipe != null:
				next_plants[recipe.result_plant_id] = true

	_discovered_fusions = next_fusions
	_discovered_plants = next_plants
	_discovered_zombies = next_zombies
	return issues


func reset_almanac_state() -> void:
	_discovered_fusions.clear()
	_discovered_plants.clear()
	_discovered_zombies.clear()


# ------------------------------------------------------------------------------
# Internal Transactional Indexing & Signal Bridge
# ------------------------------------------------------------------------------

func _commit_validation_result(result: DataValidationResult) -> DataValidationResult:
	_last_validation = result
	if not result.is_valid():
		_emit_bus_signal(&"catalog_reloaded", [false, result.errors.size()])
		return result

	var next_plants: Dictionary = {}
	var next_projectiles: Dictionary = {}
	var next_zombies: Dictionary = {}
	var next_levels_num: Dictionary = {}
	var next_levels_id: Dictionary = {}
	var next_recipes_id: Dictionary = {}
	var next_pair_index: Dictionary = {}
	var next_by_plant: Dictionary = {}

	var cat: GameCatalog = result.catalog
	for proj: ProjectileData in cat.projectiles:
		next_projectiles[proj.id] = proj
	for plant: PlantData in cat.plants:
		next_plants[plant.id] = plant
	for zombie: ZombieData in cat.zombies:
		next_zombies[zombie.id] = zombie
	for level: LevelData in cat.levels:
		next_levels_num[level.level_number] = level
		next_levels_id[level.level_id] = level

	for recipe: FusionRecipe in cat.recipes:
		next_recipes_id[recipe.id] = recipe
		next_pair_index[_make_pair_key(recipe.base_plant_id, recipe.catalyst_plant_id)] = recipe
		if recipe.is_symmetric and recipe.base_plant_id != recipe.catalyst_plant_id:
			next_pair_index[_make_pair_key(recipe.catalyst_plant_id, recipe.base_plant_id)] = recipe

		_append_unique_recipe(next_by_plant, recipe.base_plant_id, recipe)
		_append_unique_recipe(next_by_plant, recipe.catalyst_plant_id, recipe)
		_append_unique_recipe(next_by_plant, recipe.result_plant_id, recipe)

	_catalog = cat
	_plants_by_id = next_plants
	_projectiles_by_id = next_projectiles
	_zombies_by_id = next_zombies
	_levels_by_number = next_levels_num
	_levels_by_id = next_levels_id
	_recipes_by_id = next_recipes_id
	_fusion_pair_index = next_pair_index
	_recipes_by_plant = next_by_plant

	# Apply the same retired-ID and result-plant rules as a restore after load.
	for plant_id: String in _discovered_plants.keys():
		if not _plants_by_id.has(plant_id):
			_discovered_plants.erase(plant_id)
	for zombie_id: String in _discovered_zombies.keys():
		if not _zombies_by_id.has(zombie_id):
			_discovered_zombies.erase(zombie_id)
	for recipe_id: String in _discovered_fusions.keys():
		var discovered: FusionRecipe = get_recipe_by_id(recipe_id)
		if discovered == null:
			_discovered_fusions.erase(recipe_id)
		else:
			_discovered_plants[discovered.result_plant_id] = true

	_emit_bus_signal(&"catalog_reloaded", [true, 0])
	return result


static func _make_pair_key(base_id: String, catalyst_id: String) -> String:
	return "%s|%s" % [base_id, catalyst_id]


static func _append_unique_recipe(index_dict: Dictionary, plant_id: String, recipe: FusionRecipe) -> void:
	var list_raw: Variant = index_dict.get(plant_id, null)
	var list: Array = []
	if list_raw is Array:
		list = list_raw
	else:
		index_dict[plant_id] = list
	if not list.has(recipe):
		list.append(recipe)


static func _sorted_dict_keys(source: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var keys: Array = source.keys()
	for i: int in range(keys.size()):
		var k: Variant = keys[i]
		if k is String:
			out.append(k as String)
	out.sort()
	return out


static func _ingest_id_list(
	raw_list: Variant,
	valid_catalog_ids: Dictionary,
	validate_against_catalog: bool,
	target_set: Dictionary,
	field_name: String,
	issues: Array[String]
) -> bool:
	if not (raw_list is Array):
		issues.append("%s must be an Array." % field_name)
		return false
	var arr: Array = raw_list
	var structurally_valid: bool = true
	for i: int in range(arr.size()):
		var item: Variant = arr[i]
		if not (item is String):
			issues.append("%s[%d] must be a String." % [field_name, i])
			structurally_valid = false
			continue
		var id_str: String = item
		if validate_against_catalog and not valid_catalog_ids.has(id_str):
			issues.append("%s[%d] references unknown ID '%s' (skipped)." % [field_name, i, id_str])
			continue
		target_set[id_str] = true
	return structurally_valid


func _emit_bus_signal(signal_name: StringName, args: Array) -> void:
	var bus: Node = _resolve_event_bus()
	if bus == null or not bus.has_signal(signal_name):
		return
	match args.size():
		0:
			bus.emit_signal(signal_name)
		1:
			bus.emit_signal(signal_name, args[0])
		2:
			bus.emit_signal(signal_name, args[0], args[1])
		3:
			bus.emit_signal(signal_name, args[0], args[1], args[2])
		_:
			push_warning("FusionRegistry._emit_bus_signal: unhandled arg count %d for '%s'." % [args.size(), str(signal_name)])


func _resolve_event_bus() -> Node:
	if _event_bus_override != null and is_instance_valid(_event_bus_override):
		return _event_bus_override
	if is_inside_tree():
		return get_node_or_null("/root/EventBus")
	return null
