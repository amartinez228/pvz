class_name DamageContext
extends RefCounted

## Mutable damage payload passed through EntityBehavior.on_before_damage()
## before HP/armor subtraction in LaneSimulator.

var target_sim_id: int = -1
var source_sim_id: int = -1
var damage_type: String = "normal"
var amount: float = 0.0
var original_amount: float = 0.0
var bypass_second_armor: bool = false
var is_ash: bool = false
var cancel: bool = false


func _init(
	p_target_id: int = -1,
	p_source_id: int = -1,
	p_amount: float = 0.0,
	p_damage_type: String = "normal",
	p_bypass_second_armor: bool = false,
	p_is_ash: bool = false
) -> void:
	target_sim_id = p_target_id
	source_sim_id = p_source_id
	amount = p_amount
	original_amount = p_amount
	damage_type = p_damage_type
	bypass_second_armor = p_bypass_second_armor
	is_ash = p_is_ash
	cancel = false
