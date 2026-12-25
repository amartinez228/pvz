class_name FusionRecipe
extends Resource

## Immutable data definition for fusing two plants on a lawn cell into a hybrid plant.

## Deterministic HP inheritance rules applied when an existing lawn plant fuses
## into result_plant_id. In symmetric recipes, the existing plant on the lawn is
## always the HP owner ("existing_*") and the newly played seed is the catalyst.
enum HpInheritanceMode {
	## Result plant starts at 100% of result_max_hp.
	FULL_HEAL = 0,
	## Result plant keeps (existing_hp / existing_max_hp) * result_max_hp.
	PRESERVE_RATIO = 1,
	## Result plant gets existing_hp + (result_max_hp - existing_max_hp).
	ADDITIVE_DELTA = 2,
	## Result plant retains existing_hp unchanged (clamped to result_max_hp).
	PRESERVE_FLAT = 3,
	## Result plant gets existing_hp + catalyst_max_hp (clamped to result_max_hp).
	ADDITIVE_CATALYST = 4,
}

## Stable unique recipe ID used for Fusion Almanac discovery persistence.
@export var id: String = ""

## PlantData.id of the base plant.
@export var base_plant_id: String = ""

## PlantData.id of the catalyst plant played onto the base plant.
@export var catalyst_plant_id: String = ""

## PlantData.id of the resulting fused hybrid plant.
@export var result_plant_id: String = ""

## Rule governing how the resulting fused plant's initial current HP is computed.
@export var hp_inheritance_mode: HpInheritanceMode = HpInheritanceMode.FULL_HEAL

## Optional VFX scene path spawned at the lawn cell when fusion triggers (Phase 2+).
@export_file("*.tscn") var vfx_scene: String = ""

## If true, base+catalyst and catalyst+base both resolve to this recipe.
@export var is_symmetric: bool = true

## Minimum Adventure level where this recipe is normally discoverable/unlocked.
@export var unlock_level: int = 1

## Short Fusion Almanac hint displayed before or after recipe discovery.
@export var almanac_hint: String = ""

## Optional flat bonus HP added after hp_inheritance_mode (still clamped to [1.0, result_max_hp]).
@export var fusion_bonus_hp: float = 0.0

## Optional PvZ Fusion catalyst side-effect key executed upon fusion
## (e.g. "", "cherry_explode_1800", "preserve_arm_timer").
@export var on_fuse_event: String = ""


static func is_valid_mode_string(mode_name: String) -> bool:
	match mode_name.to_upper():
		"FULL_HEAL", "PRESERVE_RATIO", "ADDITIVE_DELTA", "PRESERVE_FLAT", "ADDITIVE_CATALYST":
			return true
		_:
			return false


static func mode_from_string(mode_name: String) -> HpInheritanceMode:
	match mode_name.to_upper():
		"FULL_HEAL":
			return HpInheritanceMode.FULL_HEAL
		"PRESERVE_RATIO":
			return HpInheritanceMode.PRESERVE_RATIO
		"ADDITIVE_DELTA":
			return HpInheritanceMode.ADDITIVE_DELTA
		"PRESERVE_FLAT":
			return HpInheritanceMode.PRESERVE_FLAT
		"ADDITIVE_CATALYST":
			return HpInheritanceMode.ADDITIVE_CATALYST
		_:
			return HpInheritanceMode.FULL_HEAL


static func mode_to_string(mode: HpInheritanceMode) -> String:
	match mode:
		HpInheritanceMode.FULL_HEAL:
			return "FULL_HEAL"
		HpInheritanceMode.PRESERVE_RATIO:
			return "PRESERVE_RATIO"
		HpInheritanceMode.ADDITIVE_DELTA:
			return "ADDITIVE_DELTA"
		HpInheritanceMode.PRESERVE_FLAT:
			return "PRESERVE_FLAT"
		HpInheritanceMode.ADDITIVE_CATALYST:
			return "ADDITIVE_CATALYST"
		_:
			return "UNKNOWN"
