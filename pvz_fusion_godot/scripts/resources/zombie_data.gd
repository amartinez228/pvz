class_name ZombieData
extends Resource

## Immutable data definition for a standard or hybrid zombie archetype.

## Unique stable snake_case identifier.
@export var id: String = ""

## Player-facing zombie name shown in Almanac and debug overlays.
@export var display_name: String = ""

## Core body hit points (excluding armor).
@export var max_hp: float = 270.0

## Primary armor hit points (e.g. cone, bucket, hybrid helmet). 0.0 = unarmored.
@export var armor_hp: float = 0.0

## Horizontal walk speed in lawn cells per second.
@export var move_speed: float = 0.22

## Bite damage per second inflicted while eating a plant.
@export var dps: float = 100.0

## Ordered list of modular zombie ability component IDs attached dynamically on spawn.
@export var abilities: Array[String] = []

## True when this zombie is a PvZ Fusion hybrid archetype.
@export var is_hybrid: bool = false

## Primary armor category ("none", "cone", "bucket", "helmet", "fusion_armor").
@export var armor_type: String = "none"

## Secondary/shield armor HP (e.g. screen door / newspaper / handheld shield). 0.0 = none.
@export var second_armor_hp: float = 0.0

## Secondary armor category ("none", "screen_door", "newspaper", "shield").
@export var second_armor_type: String = "none"

## Descending body HP ratios in (0.0, 1.0) at which visual limb/damage drops trigger.
@export var limb_drop_thresholds: Array[float] = []

## Per-ability parameter dictionaries validated by GameDataLoader.
@export var ability_params: Dictionary = {}

## Relative weight used by procedural wave generators when selecting zombies.
@export var spawn_weight: int = 100

## Earliest wave index (1-based) in which this zombie may appear procedurally.
@export var min_wave: int = 1

## Point budget cost for procedural wave composition.
@export var threat_cost: int = 1

## Optional scene path for the zombie's Node2D/Skeleton2D visual rig (Phase 2+).
@export_file("*.tscn") var scene_rig_path: String = ""

## Almanac description.
@export_multiline var description: String = ""

## Optional fusion lineage parents for Hybrid Zombies shown in the Almanac (e.g. ["bucket_zombie", "wall_nut"]).
@export var fusion_parents: Array[String] = []

## Optional semantic tags (e.g. "elite", "shielded", "ranged", "boss").
@export var tags: Array[String] = []

## Optional Almanac grouping category ("classic", "hybrid", "elite").
@export var almanac_category: String = ""


func get_total_effective_hp() -> float:
	return max_hp + armor_hp + second_armor_hp


func get_ability_param(ability_id: String, param_key: String, default_value: Variant = null) -> Variant:
	if not ability_params.has(ability_id):
		return default_value
	var section: Variant = ability_params.get(ability_id, null)
	if section is Dictionary:
		var section_dict: Dictionary = section
		return section_dict.get(param_key, default_value)
	return default_value


func has_ability(ability_id: String) -> bool:
	return abilities.has(ability_id)


func has_tag(tag_name: String) -> bool:
	return tags.has(tag_name)
