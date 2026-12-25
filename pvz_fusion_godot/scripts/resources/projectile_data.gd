class_name ProjectileData
extends Resource

## Immutable data definition for a projectile referenced by PlantData.projectile_id
## or ZombieData ability parameters.

## Unique stable snake_case identifier.
@export var id: String = ""

## Player/debug-facing projectile label.
@export var display_name: String = ""

## Direct impact damage inflicted on the primary hit target.
@export var damage: float = 20.0

## Horizontal travel velocity expressed in lawn cells per second.
@export var speed_cells_per_sec: float = 4.0

## Area-of-effect splash radius in lawn cells (0.0 = single-target only).
@export var splash_radius_cells: float = 0.0

## Fraction of direct damage dealt to splash targets (0.0..1.0+; 0.0 = no splash damage).
@export var splash_damage_ratio: float = 0.0

## Total distinct targets this projectile can hit before despawning (1 = single-hit, -1 = infinite pierce).
@export var max_hits: int = 1

## Modular projectile behavior IDs (e.g. "linear_travel", "explode_on_hit", "drop_sun_on_hit").
@export var behaviors: Array[String] = []

## Per-behavior parameter dictionaries validated by GameDataLoader.
@export var behavior_params: Dictionary = {}

## Optional VFX scene path spawned on projectile impact (Phase 2+).
@export_file("*.tscn") var vfx_scene: String = ""


func get_behavior_param(behavior_id: String, param_key: String, default_value: Variant = null) -> Variant:
	if not behavior_params.has(behavior_id):
		return default_value
	var section: Variant = behavior_params.get(behavior_id, null)
	if section is Dictionary:
		var section_dict: Dictionary = section
		return section_dict.get(param_key, default_value)
	return default_value


func has_behavior(behavior_id: String) -> bool:
	return behaviors.has(behavior_id)
