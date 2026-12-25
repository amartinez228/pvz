class_name PlantData
extends Resource

## Immutable data definition for a base or fused plant species.
## All fields are strictly typed and exported so instances serialize cleanly
## to/from both JSON (authoritative) and Godot .tres resource snapshots.

## Unique stable snake_case identifier (must not contain '|').
@export var id: String = ""

## Localized/player-facing plant name shown in HUD and Fusion Almanac.
@export var display_name: String = ""

## Sun cost required to plant (0 for special/fusion-only plants if unplantable directly).
@export var sun_cost: int = 0

## Seed packet recharge cooldown in seconds (0.0 for fusion-only result plants).
@export var cooldown: float = 0.0

## Base maximum hit points of this plant.
@export var max_hp: float = 300.0

## Attack interval in seconds between attack cycles (0.0 = non-attacking / passive / instant).
@export var attack_rate: float = 0.0

## Identifier referencing ProjectileData.id; empty string if plant fires no projectile.
@export var projectile_id: String = ""

## Fusion tier: 0 = base plant, 1 = Tier-1 hybrid fusion, 2+ = advanced/Odyssey fusion.
@export var tier: int = 0

## Ordered list of modular behavior component IDs attached dynamically on spawn.
@export var behaviors: Array[String] = []

## Direct/instant/explosion damage (for non-projectile behaviors; projectile hits use ProjectileData.damage).
@export var damage: float = 0.0

## True when this plant is a fusion hybrid rather than a standalone base seed.
@export var is_hybrid: bool = false

## Almanac flavor / gameplay description.
@export_multiline var description: String = ""

## Optional scene path for the plant's Node2D/Skeleton2D visual rig (Phase 2+).
@export_file("*.tscn") var scene_rig_path: String = ""

## Optional icon asset path for seed packets and Fusion Almanac cards (Phase 2+).
@export_file("*.png", "*.webp", "*.svg") var icon_path: String = ""

## Per-behavior configuration dictionary keyed by behavior ID (validated by GameDataLoader).
@export var behavior_params: Dictionary = {}

## Optional classification tags (e.g. "shooter", "producer", "defensive", "explosive", "fire").
@export var tags: Array[String] = []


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


func has_tag(tag_name: String) -> bool:
	return tags.has(tag_name)
