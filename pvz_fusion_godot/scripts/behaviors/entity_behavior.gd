class_name EntityBehavior
extends Node

## Base Node component attached dynamically to PlantEntity or ZombieEntity
## instances from PlantData.behaviors / ZombieData.abilities via BehaviorFactory.

var behavior_id: String = ""
var entity: Node = null
var params: Dictionary = {}
var sim_context: SimContext = null


func setup(p_behavior_id: String, p_entity: Node, p_params: Dictionary, p_ctx: SimContext) -> void:
	behavior_id = p_behavior_id
	entity = p_entity
	params = p_params
	sim_context = p_ctx
	name = "Behavior_%s" % p_behavior_id


## Invoked once immediately after the entity finishes spawning on the lawn.
func on_spawn() -> void:
	pass


## Fixed 60 Hz simulation update driven exclusively by LaneSimulator/LawnController.
func on_sim_tick(_delta: float) -> void:
	pass


## Runs before HP/armor subtraction. Behaviors may scale dmg_ctx.amount or set dmg_ctx.cancel = true.
func on_before_damage(_dmg_ctx: DamageContext) -> void:
	pass


## Runs after non-cancelled damage is applied.
func on_damaged(_amount: float, _damage_type: String) -> void:
	pass


## Invoked ONLY on combat death ("killed") or combat self-detonation ("detonated").
## Never invoked on "fused" or "shoveled" removals.
func on_death(_reason: String) -> void:
	pass


## Invoked once after this entity triggers an AoE explosion / detonation.
func on_explosion_resolved(_hit_target_ids: Array[int], _killed_target_ids: Array[int]) -> void:
	pass


## Invoked when a projectile fired by this entity strikes a target.
func on_projectile_hit_target(_target_sim_id: int, _projectile_id: String, _hit_world_pos: Vector2) -> void:
	pass


## Invoked when primary ("first") or secondary ("second") armor breaks (transitions from > 0 to <= 0).
func on_armor_broken(_armor_layer: String = "any") -> void:
	pass


## Optional hook allowing dynamic_attack_rate to adjust firing intervals cleanly.
func get_attack_rate_override(base_rate: float) -> float:
	return base_rate


# ------------------------------------------------------------------------------
# Strictly Typed Parameter Accessors (Godot 4.3 warning=2 Safe)
# ------------------------------------------------------------------------------

func _param_float(key: String, default_value: float) -> float:
	var raw: Variant = params.get(key, null)
	if raw is float:
		var f: float = raw
		return f
	if raw is int:
		var iv: int = raw
		return float(iv)
	return default_value


func _param_int(key: String, default_value: int) -> int:
	var raw: Variant = params.get(key, null)
	if raw is int:
		var iv: int = raw
		return iv
	if raw is float:
		var fv: float = raw
		return int(fv)
	return default_value


func _param_bool(key: String, default_value: bool) -> bool:
	var raw: Variant = params.get(key, null)
	if raw is bool:
		return raw
	return default_value


func _param_string(key: String, default_value: String) -> String:
	var raw: Variant = params.get(key, null)
	if raw is String:
		return raw
	return default_value


func _param_float_array(key: String, default_value: Array[float] = []) -> Array[float]:
	var raw: Variant = params.get(key, null)
	if not (raw is Array):
		return default_value
	var out: Array[float] = []
	var arr: Array = raw
	for i: int in range(arr.size()):
		var item: Variant = arr[i]
		if item is float:
			var f_item: float = item
			out.append(f_item)
		elif item is int:
			var i_item: int = item
			out.append(float(i_item))
	return out
