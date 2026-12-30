class_name GameDataLoader
extends RefCounted

## Stateless, strictly-typed JSON and .tres parser & validator producing an immutable GameCatalog.
## Zero dependency on Autoloads so dependency flow remains strictly acyclic:
##   Resources -> (no services)
##   GameDataLoader -> Resources + DataValidationResult
##   FusionRegistry -> GameDataLoader + Resources + EventBus

const SUPPORTED_SCHEMA_VERSION: int = 1
const MAX_SAFE_JSON_INT: float = 9007199254740991.0

const ALLOWED_ARMOR_TYPES: PackedStringArray = [
	"none",
	"cone",
	"bucket",
	"helmet",
	"fusion_armor",
	"screen_door",
	"newspaper",
	"shield",
]

const ALLOWED_BIOMES: PackedStringArray = [
	"day_lawn",
	"night_lawn",
	"pool_lawn",
	"fog_lawn",
	"roof_lawn",
]

const ALLOWED_ON_FUSE_EVENTS: PackedStringArray = [
	"",
	"cherry_explode_1800",
	"preserve_arm_timer",
]

const SCENE_ASSET_EXTS: PackedStringArray = [".tscn"]
const ICON_ASSET_EXTS: PackedStringArray = [".png", ".webp", ".svg"]

## Declarative parameter type schemas per behavior/ability ID.
## Type codes: "int", "float", "bool", "string", "float_array".
const PLANT_BEHAVIOR_SCHEMAS: Dictionary = {
	"shoot_projectile": {
		"shots_per_volley": "int",
		"volley_interval": "float",
		"range_cells": "float",
		"detect_lane_zombies": "bool",
		"secondary_projectile_id": "string",
		"secondary_chance": "float",
		"rear_shots_per_volley": "int",
		"rear_range_cells": "float",
		"rear_projectile_id": "string",
	},
	"produce_sun": {
		"sun_amount": "int",
		"produce_interval": "float",
		"initial_delay": "float",
		"burst_count": "int",
	},
	"defensive_wall": {
		"damage_stage_ratios": "float_array",
		"thorns_damage": "float",
		"explosion_resist_ratio": "float",
	},
	"armed_landmine": {
		"arm_time": "float",
		"explosion_radius_cells": "float",
		"explosion_damage": "float",
		"trigger_radius_cells": "float",
	},
	"instant_explode": {
		"fuse_delay": "float",
		"explosion_radius_cells": "float",
		"explosion_damage": "float",
		"lane_span": "int",
	},
	"explode_on_death": {
		"explosion_radius_cells": "float",
		"explosion_damage": "float",
		"lane_span": "int",
	},
	"explode_on_bite": {
		"explosion_radius_cells": "float",
		"explosion_damage": "float",
		"lane_span": "int",
		"cooldown": "float",
	},
	"damage_reflect": {
		"reflect_damage": "float",
		"cooldown": "float",
	},
	"sun_on_kill": {
		"sun_amount": "int",
		"chance": "float",
	},
	"sun_on_hit": {
		"sun_amount": "int",
		"hits_required": "int",
	},
	"sun_on_damage": {
		"sun_amount": "int",
		"hp_step": "float",
		"cooldown": "float",
		"stage_ratios": "float_array",
	},
	"sun_on_spawn": {
		"sun_amount": "int",
	},
	"sun_on_death": {
		"sun_amount": "int",
	},
	"sun_on_explode": {
		"sun_amount": "int",
		"bonus_per_kill": "int",
	},
	"cherry_heal": {
		"heal_amount": "float",
		"immune_to_cherry": "bool",
	},
	"spawn_potato_on_damage": {
		"stage_ratios": "float_array",
		"explosion_damage": "float",
		"explosion_radius_cells": "float",
	},
	"spawn_mines_on_explode": {
		"mine_plant_id": "string",
		"arm_time": "float",
		"lane_span": "int",
	},
	"radial_burst_on_death": {
		"projectile_id": "string",
		"projectile_count": "int",
	},
	"dynamic_attack_rate": {
		"min_attack_rate": "float",
		"trigger_range_cells": "float",
	},
	"knockback_pulse": {
		"push_cells": "float",
		"cooldown": "float",
		"range_cells": "float",
		"pulse_damage": "float",
	},
	"regrow_or_heal": {
		"heal_per_sec": "float",
	},
	"slow_aura": {
		"slow_factor": "float",
		"radius_cells": "float",
	},
	"chomp_devour": {
		"range_cells": "float",
		"bite_windup_sec": "float",
		"chew_duration_sec": "float",
		"max_swallow_total_hp": "float",
		"can_devour_elite": "bool",
		"elite_bite_damage": "float",
		"elite_bite_cooldown_sec": "float",
		"heal_on_devour": "float",
		"sun_on_devour": "int",
		"explode_damage_on_devour": "float",
		"explode_radius_cells": "float",
		"explode_lane_span": "int",
		"explode_is_cherry": "bool",
		"chew_spit_projectile_id": "string",
		"chew_spit_rate_sec": "float",
		"chew_sun_amount": "int",
		"chew_sun_interval_sec": "float",
	},
}

const PROJECTILE_BEHAVIOR_SCHEMAS: Dictionary = {
	"linear_travel": {},
	"splash_damage": {
		"radius_cells": "float",
		"splash_damage": "float",
		"splash_ratio": "float",
		"lane_span": "int",
	},
	"explode_on_hit": {
		"radius_cells": "float",
		"explosion_damage": "float",
		"lane_span": "int",
	},
	"drop_sun_on_hit": {
		"sun_amount": "int",
		"chance": "float",
		"hits_required": "int",
	},
	"chill_slow": {
		"slow_factor": "float",
		"duration": "float",
	},
	"pierce_lane": {
		"max_hits": "int",
	},
	"lob_arc": {
		"arc_height": "float",
	},
	"ignite_bonus": {
		"bonus_damage": "float",
	},
}

const ZOMBIE_ABILITY_SCHEMAS: Dictionary = {
	"eat_plant": {
		"bite_interval": "float",
		"bite_damage": "float",
		"bite_cycle_duration": "float",
		"bite_event_offsets": "float_array",
	},
	"armor_absorb": {
		"armor_stage_ratios": "float_array",
		"blocks_chill": "bool",
		"blocks_splash": "bool",
		"cherry_damage_mult": "float",
	},
	"shoot_projectile": {
		"projectile_id": "string",
		"attack_rate": "float",
		"damage": "float",
		"range_cells": "float",
	},
	"explode_on_death": {
		"explosion_radius_cells": "float",
		"explosion_damage": "float",
	},
	"vault_first_plant": {
		"vault_speed_mult": "float",
		"can_vault_tall": "bool",
	},
	"enrage_on_armor_break": {
		"speed_multiplier": "float",
		"dps_multiplier": "float",
		"armor_layer": "string",
	},
	"shield_block": {
		"blocks_linear": "bool",
		"pierced_by_splash": "bool",
	},
	"summon_on_death": {
		"zombie_id": "string",
		"count": "int",
	},
	"drop_sun_on_death": {
		"sun_amount": "int",
	},
}


static func load_from_json_file(json_path: String) -> DataValidationResult:
	var result: DataValidationResult = DataValidationResult.new()
	if not FileAccess.file_exists(json_path):
		result.add_error(json_path, "JSON file does not exist.")
		return result
	var file: FileAccess = FileAccess.open(json_path, FileAccess.READ)
	if file == null:
		result.add_error(json_path, "Failed to open JSON file (error code %d)." % FileAccess.get_open_error())
		return result
	var raw_text: String = file.get_as_text()
	file.close()
	return load_from_json_string(raw_text, json_path)


static func load_from_json_string(json_text: String, source_label: String = "<memory>") -> DataValidationResult:
	var result: DataValidationResult = DataValidationResult.new()
	var parser: JSON = JSON.new()
	var parse_err: Error = parser.parse(json_text)
	if parse_err != OK:
		result.add_error(
			source_label,
			"JSON syntax error on line %d: %s" % [parser.get_error_line(), parser.get_error_message()]
		)
		return result

	var root_raw: Variant = parser.data
	if not (root_raw is Dictionary):
		result.add_error(source_label, "Root JSON value must be an Object/Dictionary.")
		return result

	var root: Dictionary = root_raw
	var catalog: GameCatalog = GameCatalog.new()
	catalog.schema_version = _read_int(root, "schema_version", "schema_version", result, true, 0)

	if root.has("metadata"):
		catalog.metadata = _read_dict(root, "metadata", "metadata", result, false)

	_parse_projectiles(root, catalog, result)
	_parse_plants(root, catalog, result)
	_parse_recipes(root, catalog, result)
	_parse_zombies(root, catalog, result)
	_parse_levels(root, catalog, result)

	result.catalog = catalog
	_validate_catalog_into(catalog, result)
	return result


static func save_catalog_tres(catalog: GameCatalog, tres_path: String) -> Error:
	if catalog == null:
		return ERR_INVALID_PARAMETER
	var validation: DataValidationResult = validate_catalog(catalog)
	if not validation.is_valid():
		return ERR_INVALID_DATA
	return ResourceSaver.save(catalog, tres_path)


static func load_catalog_tres(tres_path: String) -> DataValidationResult:
	var result: DataValidationResult = DataValidationResult.new()
	if not ResourceLoader.exists(tres_path):
		result.add_error(tres_path, "Catalog .tres resource does not exist.")
		return result
	var loaded: Resource = ResourceLoader.load(tres_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if loaded == null:
		result.add_error(tres_path, "Failed to load .tres resource.")
		return result
	if not (loaded is GameCatalog):
		result.add_error(tres_path, "Loaded resource is not a GameCatalog.")
		return result
	var catalog: GameCatalog = loaded as GameCatalog
	result.catalog = catalog
	_validate_catalog_into(catalog, result)
	return result


static func validate_catalog(catalog: GameCatalog) -> DataValidationResult:
	var result: DataValidationResult = DataValidationResult.new()
	if catalog == null:
		result.add_error("catalog", "Catalog is null.")
		return result
	result.catalog = catalog
	_validate_catalog_into(catalog, result)
	return result


# ------------------------------------------------------------------------------
# Parsing helpers (JSON -> Resource)
# ------------------------------------------------------------------------------

static func _parse_projectiles(root: Dictionary, catalog: GameCatalog, result: DataValidationResult) -> void:
	var raw_list: Variant = root.get("projectiles", null)
	if raw_list == null:
		result.add_error("projectiles", "Missing required array 'projectiles'.")
		return
	if not (raw_list is Array):
		result.add_error("projectiles", "Expected Array.")
		return
	var arr: Array = raw_list
	for i: int in range(arr.size()):
		var item_path: String = "projectiles[%d]" % i
		var raw_item: Variant = arr[i]
		if not (raw_item is Dictionary):
			result.add_error(item_path, "Expected Object/Dictionary.")
			continue
		var d: Dictionary = raw_item
		var proj: ProjectileData = ProjectileData.new()
		proj.id = _read_string(d, "id", item_path + ".id", result, true, false, true)
		proj.display_name = _read_string(d, "display_name", item_path + ".display_name", result, true, false, false)
		proj.damage = _read_float(d, "damage", item_path + ".damage", result, true, 0.0)
		proj.speed_cells_per_sec = _read_float(d, "speed_cells_per_sec", item_path + ".speed_cells_per_sec", result, true, 0.0)
		proj.splash_radius_cells = _read_float(d, "splash_radius_cells", item_path + ".splash_radius_cells", result, false, 0.0)
		proj.splash_damage_ratio = _read_float(d, "splash_damage_ratio", item_path + ".splash_damage_ratio", result, false, 0.0)
		proj.max_hits = _read_int(d, "max_hits", item_path + ".max_hits", result, false, 1)
		proj.behaviors = _read_string_array(d, "behaviors", item_path + ".behaviors", result, false, true)
		proj.behavior_params = _read_dict(d, "behavior_params", item_path + ".behavior_params", result, false)
		proj.vfx_scene = _read_string(d, "vfx_scene", item_path + ".vfx_scene", result, false, true, false)
		catalog.projectiles.append(proj)


static func _parse_plants(root: Dictionary, catalog: GameCatalog, result: DataValidationResult) -> void:
	var raw_list: Variant = root.get("plants", null)
	if raw_list == null:
		result.add_error("plants", "Missing required array 'plants'.")
		return
	if not (raw_list is Array):
		result.add_error("plants", "Expected Array.")
		return
	var arr: Array = raw_list
	for i: int in range(arr.size()):
		var item_path: String = "plants[%d]" % i
		var raw_item: Variant = arr[i]
		if not (raw_item is Dictionary):
			result.add_error(item_path, "Expected Object/Dictionary.")
			continue
		var d: Dictionary = raw_item
		var plant: PlantData = PlantData.new()
		plant.id = _read_string(d, "id", item_path + ".id", result, true, false, true)
		plant.display_name = _read_string(d, "display_name", item_path + ".display_name", result, true, false, false)
		plant.sun_cost = _read_int(d, "sun_cost", item_path + ".sun_cost", result, true, 0)
		plant.cooldown = _read_float(d, "cooldown", item_path + ".cooldown", result, true, 0.0)
		plant.max_hp = _read_float(d, "max_hp", item_path + ".max_hp", result, true, 0.0)
		plant.attack_rate = _read_float(d, "attack_rate", item_path + ".attack_rate", result, true, 0.0)
		plant.projectile_id = _read_string(d, "projectile_id", item_path + ".projectile_id", result, true, true, true)
		plant.tier = _read_int(d, "tier", item_path + ".tier", result, true, 0)
		plant.behaviors = _read_string_array(d, "behaviors", item_path + ".behaviors", result, true, true)
		plant.damage = _read_float(d, "damage", item_path + ".damage", result, false, 0.0)
		plant.is_hybrid = _read_bool(d, "is_hybrid", item_path + ".is_hybrid", result, false, plant.tier > 0)
		plant.description = _read_string(d, "description", item_path + ".description", result, false, true, false)
		plant.scene_rig_path = _read_string(d, "scene_rig_path", item_path + ".scene_rig_path", result, false, true, false)
		plant.icon_path = _read_string(d, "icon_path", item_path + ".icon_path", result, false, true, false)
		plant.behavior_params = _read_dict(d, "behavior_params", item_path + ".behavior_params", result, false)
		plant.tags = _read_string_array(d, "tags", item_path + ".tags", result, false, true)
		catalog.plants.append(plant)


static func _parse_recipes(root: Dictionary, catalog: GameCatalog, result: DataValidationResult) -> void:
	var raw_list: Variant = root.get("recipes", null)
	if raw_list == null:
		result.add_error("recipes", "Missing required array 'recipes'.")
		return
	if not (raw_list is Array):
		result.add_error("recipes", "Expected Array.")
		return
	var arr: Array = raw_list
	for i: int in range(arr.size()):
		var item_path: String = "recipes[%d]" % i
		var raw_item: Variant = arr[i]
		if not (raw_item is Dictionary):
			result.add_error(item_path, "Expected Object/Dictionary.")
			continue
		var d: Dictionary = raw_item
		var recipe: FusionRecipe = FusionRecipe.new()
		recipe.id = _read_string(d, "id", item_path + ".id", result, true, false, true)
		recipe.base_plant_id = _read_string(d, "base_plant_id", item_path + ".base_plant_id", result, true, false, true)
		recipe.catalyst_plant_id = _read_string(d, "catalyst_plant_id", item_path + ".catalyst_plant_id", result, true, false, true)
		recipe.result_plant_id = _read_string(d, "result_plant_id", item_path + ".result_plant_id", result, true, false, true)
		var mode_str: String = _read_string(d, "hp_inheritance_mode", item_path + ".hp_inheritance_mode", result, true, false, false)
		if not FusionRecipe.is_valid_mode_string(mode_str):
			result.add_error(
				item_path + ".hp_inheritance_mode",
				"Invalid HpInheritanceMode '%s'. Allowed: FULL_HEAL, PRESERVE_RATIO, ADDITIVE_DELTA, PRESERVE_FLAT, ADDITIVE_CATALYST." % mode_str
			)
		else:
			recipe.hp_inheritance_mode = FusionRecipe.mode_from_string(mode_str)
		recipe.vfx_scene = _read_string(d, "vfx_scene", item_path + ".vfx_scene", result, true, true, false)
		recipe.is_symmetric = _read_bool(d, "is_symmetric", item_path + ".is_symmetric", result, false, true)
		recipe.unlock_level = _read_int(d, "unlock_level", item_path + ".unlock_level", result, false, 1)
		recipe.almanac_hint = _read_string(d, "almanac_hint", item_path + ".almanac_hint", result, false, true, false)
		recipe.fusion_bonus_hp = _read_float(d, "fusion_bonus_hp", item_path + ".fusion_bonus_hp", result, false, 0.0)
		recipe.on_fuse_event = _read_string(d, "on_fuse_event", item_path + ".on_fuse_event", result, false, true, false)
		catalog.recipes.append(recipe)


static func _parse_zombies(root: Dictionary, catalog: GameCatalog, result: DataValidationResult) -> void:
	var raw_list: Variant = root.get("zombies", null)
	if raw_list == null:
		result.add_error("zombies", "Missing required array 'zombies'.")
		return
	if not (raw_list is Array):
		result.add_error("zombies", "Expected Array.")
		return
	var arr: Array = raw_list
	for i: int in range(arr.size()):
		var item_path: String = "zombies[%d]" % i
		var raw_item: Variant = arr[i]
		if not (raw_item is Dictionary):
			result.add_error(item_path, "Expected Object/Dictionary.")
			continue
		var d: Dictionary = raw_item
		var zombie: ZombieData = ZombieData.new()
		zombie.id = _read_string(d, "id", item_path + ".id", result, true, false, true)
		zombie.display_name = _read_string(d, "display_name", item_path + ".display_name", result, true, false, false)
		zombie.max_hp = _read_float(d, "max_hp", item_path + ".max_hp", result, true, 0.0)
		zombie.armor_hp = _read_float(d, "armor_hp", item_path + ".armor_hp", result, true, 0.0)
		zombie.move_speed = _read_float(d, "move_speed", item_path + ".move_speed", result, true, 0.0)
		zombie.dps = _read_float(d, "dps", item_path + ".dps", result, true, 0.0)
		zombie.abilities = _read_string_array(d, "abilities", item_path + ".abilities", result, true, true)
		zombie.is_hybrid = _read_bool(d, "is_hybrid", item_path + ".is_hybrid", result, true, false)
		zombie.armor_type = _read_string(d, "armor_type", item_path + ".armor_type", result, false, false, false)
		if zombie.armor_type.is_empty():
			zombie.armor_type = "none"
		zombie.second_armor_hp = _read_float(d, "second_armor_hp", item_path + ".second_armor_hp", result, false, 0.0)
		zombie.second_armor_type = _read_string(d, "second_armor_type", item_path + ".second_armor_type", result, false, false, false)
		if zombie.second_armor_type.is_empty():
			zombie.second_armor_type = "none"
		zombie.limb_drop_thresholds = _read_float_array(d, "limb_drop_thresholds", item_path + ".limb_drop_thresholds", result, false, 0.0, 1.0)
		zombie.ability_params = _read_dict(d, "ability_params", item_path + ".ability_params", result, false)
		zombie.spawn_weight = _read_int(d, "spawn_weight", item_path + ".spawn_weight", result, false, 100)
		zombie.min_wave = _read_int(d, "min_wave", item_path + ".min_wave", result, false, 1)
		zombie.threat_cost = _read_int(d, "threat_cost", item_path + ".threat_cost", result, false, 1)
		zombie.scene_rig_path = _read_string(d, "scene_rig_path", item_path + ".scene_rig_path", result, false, true, false)
		zombie.description = _read_string(d, "description", item_path + ".description", result, false, true, false)
		zombie.fusion_parents = _read_string_array(d, "fusion_parents", item_path + ".fusion_parents", result, false, true)
		zombie.tags = _read_string_array(d, "tags", item_path + ".tags", result, false, true)
		zombie.almanac_category = _read_string(d, "almanac_category", item_path + ".almanac_category", result, false, true, false)
		catalog.zombies.append(zombie)


static func _parse_levels(root: Dictionary, catalog: GameCatalog, result: DataValidationResult) -> void:
	var raw_list: Variant = root.get("levels", null)
	if raw_list == null:
		result.add_error("levels", "Missing required array 'levels'.")
		return
	if not (raw_list is Array):
		result.add_error("levels", "Expected Array.")
		return
	var arr: Array = raw_list
	for i: int in range(arr.size()):
		var item_path: String = "levels[%d]" % i
		var raw_item: Variant = arr[i]
		if not (raw_item is Dictionary):
			result.add_error(item_path, "Expected Object/Dictionary.")
			continue
		var d: Dictionary = raw_item
		var level: LevelData = LevelData.new()
		level.level_number = _read_int(d, "level_number", item_path + ".level_number", result, true, 1)
		level.starting_sun = _read_int(d, "starting_sun", item_path + ".starting_sun", result, true, 50)
		level.wave_count = _read_int(d, "wave_count", item_path + ".wave_count", result, true, 0)
		level.difficulty_multiplier = _read_float(d, "difficulty_multiplier", item_path + ".difficulty_multiplier", result, true, 1.0)
		level.unlocked_plants = _read_string_array(d, "unlocked_plants", item_path + ".unlocked_plants", result, true, true)
		level.level_id = _read_string(d, "level_id", item_path + ".level_id", result, false, true, true)
		if level.level_id.is_empty():
			level.level_id = "level_%d" % level.level_number
		level.display_name = _read_string(d, "display_name", item_path + ".display_name", result, false, true, false)
		level.biome = _read_string(d, "biome", item_path + ".biome", result, false, true, false)
		if level.biome.is_empty():
			level.biome = "day_lawn"
		level.lane_count = _read_int(d, "lane_count", item_path + ".lane_count", result, false, 5)
		level.col_count = _read_int(d, "col_count", item_path + ".col_count", result, false, 9)
		level.first_wave_delay = _read_float(d, "first_wave_delay", item_path + ".first_wave_delay", result, false, 15.0)
		level.wave_advance_hp_ratio = _read_float(d, "wave_advance_hp_ratio", item_path + ".wave_advance_hp_ratio", result, false, 0.40)
		level.wave_advance_hp_ratio_max = _read_float(d, "wave_advance_hp_ratio_max", item_path + ".wave_advance_hp_ratio_max", result, false, level.wave_advance_hp_ratio)
		level.wave_min_interval = _read_float(d, "wave_min_interval", item_path + ".wave_min_interval", result, false, 4.2)
		level.wave_early_advance_delay = _read_float(d, "wave_early_advance_delay", item_path + ".wave_early_advance_delay", result, false, 1.8)
		level.wave_max_interval = _read_float(d, "wave_max_interval", item_path + ".wave_max_interval", result, false, 30.0)
		level.flag_wave_delay = _read_float(d, "flag_wave_delay", item_path + ".flag_wave_delay", result, false, 5.0)
		level.sun_drop_interval = _read_float(d, "sun_drop_interval", item_path + ".sun_drop_interval", result, false, 7.5)
		level.second_armor_hp_weight = _read_float(d, "second_armor_hp_weight", item_path + ".second_armor_hp_weight", result, false, 0.2)
		level.allowed_zombies = _read_string_array(d, "allowed_zombies", item_path + ".allowed_zombies", result, false, true)
		level.plant_food_waves = _read_int_array(d, "plant_food_waves", item_path + ".plant_food_waves", result, false, 1, 999)
		_parse_waves(d, level, item_path, result)
		catalog.levels.append(level)


static func _parse_waves(level_dict: Dictionary, level: LevelData, level_path: String, result: DataValidationResult) -> void:
	var raw_timeline: Variant = level_dict.get("spawn_timeline", null)
	if raw_timeline == null:
		result.add_error(level_path + ".spawn_timeline", "Missing required array 'spawn_timeline'.")
		return
	if not (raw_timeline is Array):
		result.add_error(level_path + ".spawn_timeline", "Expected Array of wave objects.")
		return
	var timeline_arr: Array = raw_timeline
	for w: int in range(timeline_arr.size()):
		var wave_path: String = "%s.spawn_timeline[%d]" % [level_path, w]
		var raw_wave: Variant = timeline_arr[w]
		if not (raw_wave is Dictionary):
			result.add_error(wave_path, "Expected Object/Dictionary.")
			continue
		var wd: Dictionary = raw_wave
		var wave: WaveData = WaveData.new()
		wave.wave_index = _read_int(wd, "wave_index", wave_path + ".wave_index", result, true, w + 1)
		wave.is_flag_wave = _read_bool(wd, "is_flag_wave", wave_path + ".is_flag_wave", result, false, false)
		wave.delay_seconds = _read_float(wd, "delay_seconds", wave_path + ".delay_seconds", result, false, 0.0)
		wave.hp_advance_threshold = _read_float(wd, "hp_advance_threshold", wave_path + ".hp_advance_threshold", result, false, -1.0)
		wave.points_budget = _read_int(wd, "points_budget", wave_path + ".points_budget", result, false, 0)

		var raw_spawns: Variant = wd.get("spawns", null)
		if raw_spawns == null:
			result.add_error(wave_path + ".spawns", "Missing required array 'spawns'.")
		elif not (raw_spawns is Array):
			result.add_error(wave_path + ".spawns", "Expected Array of spawn entries.")
		else:
			var spawns_arr: Array = raw_spawns
			for s: int in range(spawns_arr.size()):
				var spawn_path: String = "%s.spawns[%d]" % [wave_path, s]
				var raw_spawn: Variant = spawns_arr[s]
				if not (raw_spawn is Dictionary):
					result.add_error(spawn_path, "Expected Object/Dictionary.")
					continue
				var sd: Dictionary = raw_spawn
				var entry: SpawnEntry = SpawnEntry.new()
				entry.zombie_id = _read_string(sd, "zombie_id", spawn_path + ".zombie_id", result, true, false, true)
				entry.count = _read_int(sd, "count", spawn_path + ".count", result, true, 1)
				entry.lane = _read_int(sd, "lane", spawn_path + ".lane", result, false, -1)
				entry.delay_offset = _read_float(sd, "delay_offset", spawn_path + ".delay_offset", result, false, 0.0)
				entry.spawn_interval = _read_float(sd, "spawn_interval", spawn_path + ".spawn_interval", result, false, 0.0)
				wave.spawns.append(entry)
		level.spawn_timeline.append(wave)


# ------------------------------------------------------------------------------
# Referential, Domain & Schema Integrity Validation
# ------------------------------------------------------------------------------

static func _validate_catalog_into(catalog: GameCatalog, result: DataValidationResult) -> void:
	if catalog.schema_version != SUPPORTED_SCHEMA_VERSION:
		result.add_error(
			"schema_version",
			"Unsupported schema_version %d (expected %d)." % [catalog.schema_version, SUPPORTED_SCHEMA_VERSION]
		)

	var projectile_ids: Dictionary = {}
	var plant_ids: Dictionary = {}
	var zombie_ids: Dictionary = {}
	var recipe_ids: Dictionary = {}
	var fusion_pair_owners: Dictionary = {}
	var level_numbers: Dictionary = {}
	var level_ids: Dictionary = {}

	# 1. Validate Projectiles
	for i: int in range(catalog.projectiles.size()):
		var p_path: String = "projectiles[%d]" % i
		var proj: ProjectileData = catalog.projectiles[i]
		if proj == null:
			result.add_error(p_path, "Null ProjectileData element.")
			continue
		_validate_id_field(proj.id, p_path + ".id", projectile_ids, result)
		if proj.display_name.strip_edges().is_empty():
			result.add_error(p_path + ".display_name", "Must be non-empty.")
		if proj.damage < 0.0 or proj.damage > 1000000.0 or not is_finite(proj.damage):
			result.add_error(p_path + ".damage", "Must be finite and in [0.0, 1000000.0].")
		if proj.speed_cells_per_sec < 0.001 or proj.speed_cells_per_sec > 1000.0 or not is_finite(proj.speed_cells_per_sec):
			result.add_error(p_path + ".speed_cells_per_sec", "Must be finite and in [0.001, 1000.0].")
		if proj.splash_radius_cells < 0.0 or proj.splash_radius_cells > 20.0 or not is_finite(proj.splash_radius_cells):
			result.add_error(p_path + ".splash_radius_cells", "Must be finite and in [0.0, 20.0].")
		if proj.splash_damage_ratio < 0.0 or proj.splash_damage_ratio > 10.0 or not is_finite(proj.splash_damage_ratio):
			result.add_error(p_path + ".splash_damage_ratio", "Must be finite and in [0.0, 10.0].")
		if proj.max_hits < -1 or proj.max_hits > 1000 or proj.max_hits == 0:
			result.add_error(p_path + ".max_hits", "Must be in [1, 1000] or -1 (infinite pierce).")
		_validate_behaviors_and_params(
			proj.behaviors,
			proj.behavior_params,
			PROJECTILE_BEHAVIOR_SCHEMAS,
			p_path,
			"behaviors",
			"behavior_params",
			result
		)
		_validate_optional_asset_path(proj.vfx_scene, SCENE_ASSET_EXTS, p_path + ".vfx_scene", result)

	# 2. Validate Plants
	for i: int in range(catalog.plants.size()):
		var pl_path: String = "plants[%d]" % i
		var plant: PlantData = catalog.plants[i]
		if plant == null:
			result.add_error(pl_path, "Null PlantData element.")
			continue
		_validate_id_field(plant.id, pl_path + ".id", plant_ids, result)
		for tag_index: int in range(plant.tags.size()):
			if plant.tags[tag_index].strip_edges().is_empty():
				result.add_error("%s.tags[%d]" % [pl_path, tag_index], "String element must not be empty.")
		if plant.display_name.strip_edges().is_empty():
			result.add_error(pl_path + ".display_name", "Must be non-empty.")
		if plant.sun_cost < 0 or plant.sun_cost > 100000:
			result.add_error(pl_path + ".sun_cost", "Must be in [0, 100000].")
		if plant.cooldown < 0.0 or plant.cooldown > 10000.0 or not is_finite(plant.cooldown):
			result.add_error(pl_path + ".cooldown", "Must be finite and in [0.0, 10000.0].")
		if plant.max_hp < 1.0 or plant.max_hp > 10000000.0 or not is_finite(plant.max_hp):
			result.add_error(pl_path + ".max_hp", "Must be finite and in [1.0, 10000000.0].")
		if plant.attack_rate < 0.0 or plant.attack_rate > 10000.0 or not is_finite(plant.attack_rate):
			result.add_error(pl_path + ".attack_rate", "Must be finite and in [0.0, 10000.0].")
		if plant.tier < 0 or plant.tier > 10:
			result.add_error(pl_path + ".tier", "Must be in [0, 10].")
		if plant.damage < 0.0 or plant.damage > 10000000.0 or not is_finite(plant.damage):
			result.add_error(pl_path + ".damage", "Must be finite and in [0.0, 10000000.0].")
		if not plant.projectile_id.is_empty() and not projectile_ids.has(plant.projectile_id):
			result.add_error(pl_path + ".projectile_id", "References unknown projectile_id '%s'." % plant.projectile_id)
		_validate_behaviors_and_params(
			plant.behaviors,
			plant.behavior_params,
			PLANT_BEHAVIOR_SCHEMAS,
			pl_path,
			"behaviors",
			"behavior_params",
			result
		)
		var sec_proj: Variant = plant.get_behavior_param("shoot_projectile", "secondary_projectile_id", "")
		if sec_proj is String:
			var sec_proj_id: String = sec_proj
			if not sec_proj_id.is_empty() and not projectile_ids.has(sec_proj_id):
				result.add_error(
					pl_path + ".behavior_params.shoot_projectile.secondary_projectile_id",
					"References unknown projectile_id '%s'." % sec_proj_id
				)
		var rear_proj: Variant = plant.get_behavior_param("shoot_projectile", "rear_projectile_id", "")
		if rear_proj is String:
			var rear_proj_id: String = rear_proj
			if not rear_proj_id.is_empty() and not projectile_ids.has(rear_proj_id):
				result.add_error(
					pl_path + ".behavior_params.shoot_projectile.rear_projectile_id",
					"References unknown projectile_id '%s'." % rear_proj_id
				)
		var burst_proj: Variant = plant.get_behavior_param("radial_burst_on_death", "projectile_id", "")
		if burst_proj is String:
			var burst_proj_id: String = burst_proj
			if not burst_proj_id.is_empty() and not projectile_ids.has(burst_proj_id):
				result.add_error(
					pl_path + ".behavior_params.radial_burst_on_death.projectile_id",
					"References unknown projectile_id '%s'." % burst_proj_id
				)
		var chomp_proj: Variant = plant.get_behavior_param("chomp_devour", "chew_spit_projectile_id", "")
		if chomp_proj is String:
			var chomp_proj_id: String = chomp_proj
			if not chomp_proj_id.is_empty() and not projectile_ids.has(chomp_proj_id):
				result.add_error(
					pl_path + ".behavior_params.chomp_devour.chew_spit_projectile_id",
					"References unknown projectile_id '%s'." % chomp_proj_id
				)
		_validate_optional_asset_path(plant.scene_rig_path, SCENE_ASSET_EXTS, pl_path + ".scene_rig_path", result)
		_validate_optional_asset_path(plant.icon_path, ICON_ASSET_EXTS, pl_path + ".icon_path", result)

	# 2b. Plant cross-references inside behavior_params (e.g. spawn_mines_on_explode.mine_plant_id)
	for i: int in range(catalog.plants.size()):
		var pl_path: String = "plants[%d]" % i
		var plant: PlantData = catalog.plants[i]
		if plant == null:
			continue
		var mine_pid_raw: Variant = plant.get_behavior_param("spawn_mines_on_explode", "mine_plant_id", "")
		if mine_pid_raw is String:
			var mine_pid: String = mine_pid_raw
			if not mine_pid.is_empty() and not plant_ids.has(mine_pid):
				result.add_error(
					pl_path + ".behavior_params.spawn_mines_on_explode.mine_plant_id",
					"References unknown plant_id '%s'." % mine_pid
				)

	# 3. Validate Fusion Recipes
	for i: int in range(catalog.recipes.size()):
		var r_path: String = "recipes[%d]" % i
		var recipe: FusionRecipe = catalog.recipes[i]
		if recipe == null:
			result.add_error(r_path, "Null FusionRecipe element.")
			continue
		_validate_id_field(recipe.id, r_path + ".id", recipe_ids, result)
		if not plant_ids.has(recipe.base_plant_id):
			result.add_error(r_path + ".base_plant_id", "References unknown plant '%s'." % recipe.base_plant_id)
		if not plant_ids.has(recipe.catalyst_plant_id):
			result.add_error(r_path + ".catalyst_plant_id", "References unknown plant '%s'." % recipe.catalyst_plant_id)
		if not plant_ids.has(recipe.result_plant_id):
			result.add_error(r_path + ".result_plant_id", "References unknown plant '%s'." % recipe.result_plant_id)
		if FusionRecipe.mode_to_string(recipe.hp_inheritance_mode) == "UNKNOWN":
			result.add_error(r_path + ".hp_inheritance_mode", "Invalid HpInheritanceMode enum value %d." % int(recipe.hp_inheritance_mode))
		if recipe.unlock_level < 1 or recipe.unlock_level > 999:
			result.add_error(r_path + ".unlock_level", "Must be in [1, 999].")
		if recipe.fusion_bonus_hp < 0.0 or recipe.fusion_bonus_hp > 1000000.0 or not is_finite(recipe.fusion_bonus_hp):
			result.add_error(r_path + ".fusion_bonus_hp", "Must be finite and in [0.0, 1000000.0].")
		if not ALLOWED_ON_FUSE_EVENTS.has(recipe.on_fuse_event):
			result.add_error(r_path + ".on_fuse_event", "Unknown on_fuse_event '%s'." % recipe.on_fuse_event)
		_validate_optional_asset_path(recipe.vfx_scene, SCENE_ASSET_EXTS, r_path + ".vfx_scene", result)

		var forward_key: String = "%s|%s" % [recipe.base_plant_id, recipe.catalyst_plant_id]
		if fusion_pair_owners.has(forward_key):
			result.add_error(
				r_path,
				"Duplicate/conflicting fusion pair '%s' already owned by recipe '%s'." % [
					forward_key,
					str(fusion_pair_owners.get(forward_key, "")),
				]
			)
		else:
			fusion_pair_owners[forward_key] = recipe.id

		if recipe.is_symmetric and recipe.base_plant_id != recipe.catalyst_plant_id:
			var reverse_key: String = "%s|%s" % [recipe.catalyst_plant_id, recipe.base_plant_id]
			if fusion_pair_owners.has(reverse_key):
				result.add_error(
					r_path,
					"Symmetric reverse fusion pair '%s' conflicts with recipe '%s'." % [
						reverse_key,
						str(fusion_pair_owners.get(reverse_key, "")),
					]
				)
			else:
				fusion_pair_owners[reverse_key] = recipe.id

	# 4. Validate Zombies (pass 1: collect IDs, validate local fields)
	for i: int in range(catalog.zombies.size()):
		var z_path: String = "zombies[%d]" % i
		var zombie: ZombieData = catalog.zombies[i]
		if zombie == null:
			result.add_error(z_path, "Null ZombieData element.")
			continue
		_validate_id_field(zombie.id, z_path + ".id", zombie_ids, result)
		if zombie.display_name.strip_edges().is_empty():
			result.add_error(z_path + ".display_name", "Must be non-empty.")
		if zombie.max_hp < 1.0 or zombie.max_hp > 10000000.0 or not is_finite(zombie.max_hp):
			result.add_error(z_path + ".max_hp", "Must be finite and in [1.0, 10000000.0].")
		if zombie.armor_hp < 0.0 or zombie.armor_hp > 10000000.0 or not is_finite(zombie.armor_hp):
			result.add_error(z_path + ".armor_hp", "Must be finite and in [0.0, 10000000.0].")
		if zombie.second_armor_hp < 0.0 or zombie.second_armor_hp > 10000000.0 or not is_finite(zombie.second_armor_hp):
			result.add_error(z_path + ".second_armor_hp", "Must be finite and in [0.0, 10000000.0].")
		if zombie.move_speed < 0.0 or zombie.move_speed > 100.0 or not is_finite(zombie.move_speed):
			result.add_error(z_path + ".move_speed", "Must be finite and in [0.0, 100.0].")
		if zombie.dps < 0.0 or zombie.dps > 1000000.0 or not is_finite(zombie.dps):
			result.add_error(z_path + ".dps", "Must be finite and in [0.0, 1000000.0].")
		if not ALLOWED_ARMOR_TYPES.has(zombie.armor_type):
			result.add_error(z_path + ".armor_type", "Unknown armor_type '%s'." % zombie.armor_type)
		if not ALLOWED_ARMOR_TYPES.has(zombie.second_armor_type):
			result.add_error(z_path + ".second_armor_type", "Unknown second_armor_type '%s'." % zombie.second_armor_type)
		if zombie.spawn_weight < 0 or zombie.spawn_weight > 100000:
			result.add_error(z_path + ".spawn_weight", "Must be in [0, 100000].")
		if zombie.min_wave < 1 or zombie.min_wave > 999:
			result.add_error(z_path + ".min_wave", "Must be in [1, 999].")
		if zombie.threat_cost < 1 or zombie.threat_cost > 1000:
			result.add_error(z_path + ".threat_cost", "Must be in [1, 1000].")
		_validate_descending_thresholds(zombie.limb_drop_thresholds, z_path + ".limb_drop_thresholds", result)
		_validate_behaviors_and_params(
			zombie.abilities,
			zombie.ability_params,
			ZOMBIE_ABILITY_SCHEMAS,
			z_path,
			"abilities",
			"ability_params",
			result
		)
		_validate_optional_asset_path(zombie.scene_rig_path, SCENE_ASSET_EXTS, z_path + ".scene_rig_path", result)
		for zt_idx: int in range(zombie.tags.size()):
			if zombie.tags[zt_idx].strip_edges().is_empty():
				result.add_error("%s.tags[%d]" % [z_path, zt_idx], "String element must not be empty.")

	# Zombies pass 2: cross-references inside ability_params (projectile_id, summon zombie_id)
	for i: int in range(catalog.zombies.size()):
		var z_path: String = "zombies[%d]" % i
		var zombie: ZombieData = catalog.zombies[i]
		if zombie == null:
			continue
		var z_proj: Variant = zombie.get_ability_param("shoot_projectile", "projectile_id", "")
		if z_proj is String:
			var z_proj_id: String = z_proj
			if not z_proj_id.is_empty() and not projectile_ids.has(z_proj_id):
				result.add_error(
					z_path + ".ability_params.shoot_projectile.projectile_id",
					"References unknown projectile_id '%s'." % z_proj_id
				)
		var summon_id_raw: Variant = zombie.get_ability_param("summon_on_death", "zombie_id", "")
		if summon_id_raw is String:
			var summon_id: String = summon_id_raw
			if not summon_id.is_empty() and not zombie_ids.has(summon_id):
				result.add_error(
					z_path + ".ability_params.summon_on_death.zombie_id",
					"References unknown zombie_id '%s'." % summon_id
				)
		for fp_idx: int in range(zombie.fusion_parents.size()):
			var fp_id: String = zombie.fusion_parents[fp_idx]
			if not plant_ids.has(fp_id) and not zombie_ids.has(fp_id):
				result.add_error(
					"%s.fusion_parents[%d]" % [z_path, fp_idx],
					"References unknown plant or zombie ID '%s'." % fp_id
				)

	# 5. Validate Levels & Waves
	for i: int in range(catalog.levels.size()):
		var l_path: String = "levels[%d]" % i
		var level: LevelData = catalog.levels[i]
		if level == null:
			result.add_error(l_path, "Null LevelData element.")
			continue
		if level.level_number < 1 or level.level_number > 9999:
			result.add_error(l_path + ".level_number", "Must be in [1, 9999].")
		elif level_numbers.has(level.level_number):
			result.add_error(l_path + ".level_number", "Duplicate level_number %d." % level.level_number)
		else:
			level_numbers[level.level_number] = true

		_validate_id_field(level.level_id, l_path + ".level_id", level_ids, result)
		if not ALLOWED_BIOMES.has(level.biome):
			result.add_error(l_path + ".biome", "Unknown biome '%s'." % level.biome)
		if level.difficulty_multiplier < 0.01 or level.difficulty_multiplier > 100.0 or not is_finite(level.difficulty_multiplier):
			result.add_error(l_path + ".difficulty_multiplier", "Must be finite and in [0.01, 100.0].")
		if level.starting_sun < 0 or level.starting_sun > 100000:
			result.add_error(l_path + ".starting_sun", "Must be in [0, 100000].")
		if level.lane_count < 1 or level.lane_count > 12:
			result.add_error(l_path + ".lane_count", "Must be in [1, 12].")
		if level.col_count < 1 or level.col_count > 20:
			result.add_error(l_path + ".col_count", "Must be in [1, 20].")
		if level.first_wave_delay < 0.0 or level.first_wave_delay > 600.0 or not is_finite(level.first_wave_delay):
			result.add_error(l_path + ".first_wave_delay", "Must be finite and in [0.0, 600.0].")
		if level.wave_min_interval < 0.0 or level.wave_min_interval > 600.0 or not is_finite(level.wave_min_interval):
			result.add_error(l_path + ".wave_min_interval", "Must be finite and in [0.0, 600.0].")
		if level.wave_max_interval < 0.0 or level.wave_max_interval > 600.0 or not is_finite(level.wave_max_interval):
			result.add_error(l_path + ".wave_max_interval", "Must be finite and in [0.0, 600.0].")
		if level.wave_early_advance_delay < 0.0 or level.wave_early_advance_delay > 600.0 or not is_finite(level.wave_early_advance_delay):
			result.add_error(l_path + ".wave_early_advance_delay", "Must be finite and in [0.0, 600.0].")
		if level.flag_wave_delay < 0.0 or level.flag_wave_delay > 120.0 or not is_finite(level.flag_wave_delay):
			result.add_error(l_path + ".flag_wave_delay", "Must be finite and in [0.0, 120.0].")
		if level.sun_drop_interval < 0.0 or level.sun_drop_interval > 600.0 or not is_finite(level.sun_drop_interval):
			result.add_error(l_path + ".sun_drop_interval", "Must be finite and in [0.0, 600.0].")
		if level.second_armor_hp_weight < 0.0 or level.second_armor_hp_weight > 1.0 or not is_finite(level.second_armor_hp_weight):
			result.add_error(l_path + ".second_armor_hp_weight", "Must be finite and in [0.0, 1.0].")
		if level.wave_advance_hp_ratio < 0.0 or level.wave_advance_hp_ratio > 1.0 or not is_finite(level.wave_advance_hp_ratio):
			result.add_error(l_path + ".wave_advance_hp_ratio", "Must be finite and in [0.0, 1.0].")
		if level.wave_advance_hp_ratio_max < 0.0 or level.wave_advance_hp_ratio_max > 1.0 or not is_finite(level.wave_advance_hp_ratio_max):
			result.add_error(l_path + ".wave_advance_hp_ratio_max", "Must be finite and in [0.0, 1.0].")
		if level.wave_min_interval > level.wave_max_interval:
			result.add_error(
				l_path + ".wave_min_interval",
				"wave_min_interval (%.2f) cannot exceed wave_max_interval (%.2f)." % [
					level.wave_min_interval,
					level.wave_max_interval,
				]
			)
		if level.wave_advance_hp_ratio > level.wave_advance_hp_ratio_max:
			result.add_error(
				l_path + ".wave_advance_hp_ratio",
				"wave_advance_hp_ratio (%.2f) cannot exceed wave_advance_hp_ratio_max (%.2f)." % [
					level.wave_advance_hp_ratio,
					level.wave_advance_hp_ratio_max,
				]
			)
		if level.wave_count < 1 or level.wave_count > 999:
			result.add_error(l_path + ".wave_count", "Must be in [1, 999].")
		if level.wave_count != level.spawn_timeline.size():
			result.add_error(
				l_path + ".wave_count",
				"wave_count (%d) does not match spawn_timeline.size() (%d)." % [
					level.wave_count,
					level.spawn_timeline.size(),
				]
			)

		for up_idx: int in range(level.unlocked_plants.size()):
			var pid: String = level.unlocked_plants[up_idx]
			if not plant_ids.has(pid):
				result.add_error(
					"%s.unlocked_plants[%d]" % [l_path, up_idx],
					"References unknown plant_id '%s'." % pid
				)

		var allowed_set: Dictionary = {}
		for az_idx: int in range(level.allowed_zombies.size()):
			var zid: String = level.allowed_zombies[az_idx]
			if not zombie_ids.has(zid):
				result.add_error(
					"%s.allowed_zombies[%d]" % [l_path, az_idx],
					"References unknown zombie_id '%s'." % zid
				)
			else:
				allowed_set[zid] = true

		for pfw_idx: int in range(level.plant_food_waves.size()):
			var pfw: int = level.plant_food_waves[pfw_idx]
			if pfw < 1 or pfw > level.wave_count:
				result.add_error(
					"%s.plant_food_waves[%d]" % [l_path, pfw_idx],
					"Plant Food wave %d out of range [1, %d]." % [pfw, level.wave_count]
				)

		for w: int in range(level.spawn_timeline.size()):
			var w_path: String = "%s.spawn_timeline[%d]" % [l_path, w]
			var wave: WaveData = level.spawn_timeline[w]
			if wave == null:
				result.add_error(w_path, "Null WaveData element.")
				continue
			if wave.wave_index != w + 1:
				result.add_error(
					w_path + ".wave_index",
					"Expected sequential 1-based wave_index %d, got %d." % [w + 1, wave.wave_index]
				)
			if wave.delay_seconds < 0.0 or wave.delay_seconds > 600.0 or not is_finite(wave.delay_seconds):
				result.add_error(w_path + ".delay_seconds", "Must be finite and in [0.0, 600.0].")
			if wave.points_budget < 0 or wave.points_budget > 100000:
				result.add_error(w_path + ".points_budget", "Must be in [0, 100000].")
			if not is_finite(wave.hp_advance_threshold) or (wave.hp_advance_threshold != -1.0 and (wave.hp_advance_threshold < 0.0 or wave.hp_advance_threshold > 1.0)):
				result.add_error(
					w_path + ".hp_advance_threshold",
					"Must be finite and either -1.0 (inherit) or within [0.0, 1.0]."
				)
			if wave.spawns.is_empty():
				result.add_error(w_path + ".spawns", "Wave must contain at least one SpawnEntry.")
			for s: int in range(wave.spawns.size()):
				var s_path: String = "%s.spawns[%d]" % [w_path, s]
				var entry: SpawnEntry = wave.spawns[s]
				if entry == null:
					result.add_error(s_path, "Null SpawnEntry element.")
					continue
				if not zombie_ids.has(entry.zombie_id):
					result.add_error(s_path + ".zombie_id", "References unknown zombie_id '%s'." % entry.zombie_id)
				elif not allowed_set.is_empty() and not allowed_set.has(entry.zombie_id):
					result.add_error(
						s_path + ".zombie_id",
						"Zombie '%s' is not listed in level.allowed_zombies." % entry.zombie_id
					)
				if entry.count < 1 or entry.count > 1000:
					result.add_error(s_path + ".count", "Must be in [1, 1000].")
				if entry.lane != -1 and (entry.lane < 0 or entry.lane >= level.lane_count):
					result.add_error(
						s_path + ".lane",
						"Lane %d out of range (-1 or 0..%d)." % [entry.lane, level.lane_count - 1]
					)
				if entry.delay_offset < 0.0 or entry.delay_offset > 600.0 or not is_finite(entry.delay_offset):
					result.add_error(s_path + ".delay_offset", "Must be finite and in [0.0, 600.0].")
				if entry.spawn_interval < 0.0 or entry.spawn_interval > 600.0 or not is_finite(entry.spawn_interval):
					result.add_error(s_path + ".spawn_interval", "Must be finite and in [0.0, 600.0].")


static func _validate_id_field(id_value: String, path: String, seen_ids: Dictionary, result: DataValidationResult) -> void:
	if id_value.strip_edges().is_empty():
		result.add_error(path, "ID must be non-empty.")
		return
	if id_value.contains("|"):
		result.add_error(path, "ID '%s' must not contain reserved delimiter '|'." % id_value)
		return
	if seen_ids.has(id_value):
		result.add_error(path, "Duplicate ID '%s'." % id_value)
		return
	seen_ids[id_value] = true


static func _validate_descending_thresholds(thresholds: Array[float], path: String, result: DataValidationResult) -> void:
	var prev: float = 1.0
	for i: int in range(thresholds.size()):
		var t: float = thresholds[i]
		if not is_finite(t) or t <= 0.0 or t >= 1.0:
			result.add_error("%s[%d]" % [path, i], "Threshold %.3f must be strictly inside (0.0, 1.0)." % t)
		elif t >= prev:
			result.add_error("%s[%d]" % [path, i], "Thresholds must be strictly descending (%.3f >= %.3f)." % [t, prev])
		prev = t


static func _validate_behaviors_and_params(
	behavior_list: Array[String],
	params_dict: Dictionary,
	schemas: Dictionary,
	entity_path: String,
	list_field: String,
	params_field: String,
	result: DataValidationResult
) -> void:
	var active_set: Dictionary = {}
	for i: int in range(behavior_list.size()):
		var b_id: String = behavior_list[i]
		var item_path: String = "%s.%s[%d]" % [entity_path, list_field, i]
		if not schemas.has(b_id):
			result.add_error(item_path, "Unknown behavior/ability '%s'." % b_id)
		elif active_set.has(b_id):
			result.add_error(item_path, "Duplicate behavior/ability '%s'." % b_id)
		else:
			active_set[b_id] = true

	var param_keys: Array = params_dict.keys()
	for i: int in range(param_keys.size()):
		var raw_key: Variant = param_keys[i]
		if not (raw_key is String):
			result.add_error("%s.%s" % [entity_path, params_field], "Behavior param keys must be String.")
			continue
		var b_key: String = raw_key
		var section_path: String = "%s.%s.%s" % [entity_path, params_field, b_key]
		if not active_set.has(b_key):
			result.add_error(section_path, "Parameters provided for '%s' which is not in %s." % [b_key, list_field])
			continue
		var raw_section: Variant = params_dict.get(b_key, null)
		if not (raw_section is Dictionary):
			result.add_error(section_path, "Expected Object/Dictionary of parameters.")
			continue
		var section: Dictionary = raw_section
		var schema_raw: Variant = schemas.get(b_key, null)
		var schema: Dictionary = {}
		if schema_raw is Dictionary:
			schema = schema_raw as Dictionary
		var field_keys: Array = section.keys()
		for j: int in range(field_keys.size()):
			var raw_fk: Variant = field_keys[j]
			if not (raw_fk is String):
				result.add_error(section_path, "Parameter names must be String.")
				continue
			var fk: String = raw_fk
			var fk_path: String = "%s.%s" % [section_path, fk]
			if not schema.has(fk):
				result.add_error(fk_path, "Unknown parameter '%s' for behavior '%s'." % [fk, b_key])
				continue
			var expected_type_raw: Variant = schema.get(fk, "")
			var expected_type: String = ""
			if expected_type_raw is String:
				expected_type = expected_type_raw as String
			_validate_param_value_type(section.get(fk, null), expected_type, fk_path, result)


static func _validate_param_value_type(
	value: Variant,
	expected_type: String,
	path: String,
	result: DataValidationResult
) -> void:
	match expected_type:
		"int":
			if value is int:
				return
			if value is float:
				var fv: float = value
				if is_finite(fv) and floorf(fv) == fv and absf(fv) <= MAX_SAFE_JSON_INT:
					return
			result.add_error(path, "Expected integer value.")
		"float":
			if value is int:
				return
			if value is float:
				var fv: float = value
				if is_finite(fv):
					return
			result.add_error(path, "Expected finite numeric value.")
		"bool":
			if not (value is bool):
				result.add_error(path, "Expected boolean value.")
		"string":
			if not (value is String):
				result.add_error(path, "Expected String value.")
		"float_array":
			if not (value is Array):
				result.add_error(path, "Expected Array of numbers.")
				return
			var arr: Array = value
			for idx: int in range(arr.size()):
				var elem: Variant = arr[idx]
				if elem is int:
					continue
				if elem is float:
					var ef: float = elem
					if is_finite(ef):
						continue
				result.add_error("%s[%d]" % [path, idx], "Expected finite numeric element.")


static func _validate_optional_asset_path(
	asset_path: String,
	allowed_exts: PackedStringArray,
	field_path: String,
	result: DataValidationResult
) -> void:
	if asset_path.is_empty():
		return
	if not asset_path.begins_with("res://"):
		result.add_error(field_path, "Asset path '%s' must start with 'res://'." % asset_path)
		return
	var ext_ok: bool = false
	for i: int in range(allowed_exts.size()):
		var ext: String = allowed_exts[i]
		if asset_path.ends_with(ext):
			ext_ok = true
			break
	if not ext_ok:
		result.add_error(field_path, "Asset path '%s' has unsupported extension." % asset_path)
		return
	if not FileAccess.file_exists(asset_path) and not ResourceLoader.exists(asset_path):
		result.add_warning(field_path, "Optional asset '%s' does not exist yet (expected in Phase 2+)." % asset_path)


# ------------------------------------------------------------------------------
# Strict Primitive JSON Readers
# ------------------------------------------------------------------------------

static func _read_string(
	dict: Dictionary,
	key: String,
	path: String,
	result: DataValidationResult,
	required: bool,
	allow_empty: bool,
	forbid_pipe: bool
) -> String:
	if not dict.has(key):
		if required:
			result.add_error(path, "Missing required string field.")
		return ""
	var raw: Variant = dict.get(key, null)
	if not (raw is String):
		result.add_error(path, "Expected String.")
		return ""
	var value: String = raw
	if not allow_empty and value.strip_edges().is_empty():
		result.add_error(path, "String must not be empty.")
	if forbid_pipe and value.contains("|"):
		result.add_error(path, "Identifier must not contain '|'.")
	return value


static func _read_int(
	dict: Dictionary,
	key: String,
	path: String,
	result: DataValidationResult,
	required: bool,
	default_val: int
) -> int:
	if not dict.has(key):
		if required:
			result.add_error(path, "Missing required integer field.")
		return default_val
	var raw: Variant = dict.get(key, null)
	var parsed: int = default_val
	if raw is int:
		parsed = raw
	elif raw is float:
		var fv: float = raw
		if not is_finite(fv) or floorf(fv) != fv or absf(fv) > MAX_SAFE_JSON_INT:
			result.add_error(path, "Expected exact integer, got non-integral or non-finite number %s." % str(fv))
			return default_val
		parsed = int(fv)
	else:
		result.add_error(path, "Expected integer.")
		return default_val
	return parsed


static func _read_float(
	dict: Dictionary,
	key: String,
	path: String,
	result: DataValidationResult,
	required: bool,
	default_val: float
) -> float:
	if not dict.has(key):
		if required:
			result.add_error(path, "Missing required float field.")
		return default_val
	var raw: Variant = dict.get(key, null)
	var parsed: float = default_val
	if raw is int:
		var iv: int = raw
		parsed = float(iv)
	elif raw is float:
		var fv: float = raw
		if not is_finite(fv):
			result.add_error(path, "Float value must be finite.")
			return default_val
		parsed = fv
	else:
		result.add_error(path, "Expected number.")
		return default_val
	return parsed


static func _read_bool(
	dict: Dictionary,
	key: String,
	path: String,
	result: DataValidationResult,
	required: bool,
	default_val: bool
) -> bool:
	if not dict.has(key):
		if required:
			result.add_error(path, "Missing required boolean field.")
		return default_val
	var raw: Variant = dict.get(key, null)
	if not (raw is bool):
		result.add_error(path, "Expected boolean.")
		return default_val
	var bv: bool = raw
	return bv


static func _read_string_array(
	dict: Dictionary,
	key: String,
	path: String,
	result: DataValidationResult,
	required: bool,
	forbid_empty_items: bool
) -> Array[String]:
	var out: Array[String] = []
	if not dict.has(key):
		if required:
			result.add_error(path, "Missing required string array field.")
		return out
	var raw: Variant = dict.get(key, null)
	if not (raw is Array):
		result.add_error(path, "Expected Array of Strings.")
		return out
	var arr: Array = raw
	for i: int in range(arr.size()):
		var elem: Variant = arr[i]
		if not (elem is String):
			result.add_error("%s[%d]" % [path, i], "Expected String element.")
			continue
		var s: String = elem
		if forbid_empty_items and s.strip_edges().is_empty():
			result.add_error("%s[%d]" % [path, i], "String element must not be empty.")
			continue
		out.append(s)
	return out


static func _read_float_array(
	dict: Dictionary,
	key: String,
	path: String,
	result: DataValidationResult,
	required: bool,
	min_val: float,
	max_val: float
) -> Array[float]:
	var out: Array[float] = []
	if not dict.has(key):
		if required:
			result.add_error(path, "Missing required float array field.")
		return out
	var raw: Variant = dict.get(key, null)
	if not (raw is Array):
		result.add_error(path, "Expected Array of numbers.")
		return out
	var arr: Array = raw
	for i: int in range(arr.size()):
		var elem: Variant = arr[i]
		var fv: float = 0.0
		if elem is int:
			var iv: int = elem
			fv = float(iv)
		elif elem is float:
			fv = elem
			if not is_finite(fv):
				result.add_error("%s[%d]" % [path, i], "Float element must be finite.")
				continue
		else:
			result.add_error("%s[%d]" % [path, i], "Expected numeric element.")
			continue
		if fv < min_val or fv > max_val:
			result.add_error("%s[%d]" % [path, i], "Value %.4f out of range [%.4f, %.4f]." % [fv, min_val, max_val])
			continue
		out.append(fv)
	return out


static func _read_int_array(
	dict: Dictionary,
	key: String,
	path: String,
	result: DataValidationResult,
	required: bool,
	min_val: int,
	max_val: int
) -> Array[int]:
	var out: Array[int] = []
	if not dict.has(key):
		if required:
			result.add_error(path, "Missing required int array field.")
		return out
	var raw: Variant = dict.get(key, null)
	if not (raw is Array):
		result.add_error(path, "Expected Array of integers.")
		return out
	var arr: Array = raw
	for i: int in range(arr.size()):
		var elem: Variant = arr[i]
		var iv: int = 0
		if elem is int:
			iv = elem
		elif elem is float:
			var fv: float = elem
			if not is_finite(fv) or floorf(fv) != fv or absf(fv) > MAX_SAFE_JSON_INT:
				result.add_error("%s[%d]" % [path, i], "Expected exact integer.")
				continue
			iv = int(fv)
		else:
			result.add_error("%s[%d]" % [path, i], "Expected integer element.")
			continue
		if iv < min_val or iv > max_val:
			result.add_error("%s[%d]" % [path, i], "Value %d out of range [%d, %d]." % [iv, min_val, max_val])
			continue
		out.append(iv)
	return out


static func _read_dict(
	dict: Dictionary,
	key: String,
	path: String,
	result: DataValidationResult,
	required: bool
) -> Dictionary:
	if not dict.has(key):
		if required:
			result.add_error(path, "Missing required object/dictionary field.")
		return {}
	var raw: Variant = dict.get(key, null)
	if not (raw is Dictionary):
		result.add_error(path, "Expected Object/Dictionary.")
		return {}
	var d: Dictionary = raw
	return d.duplicate(true)
