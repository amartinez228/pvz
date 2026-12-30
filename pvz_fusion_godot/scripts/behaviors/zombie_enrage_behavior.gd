class_name ZombieEnrageBehavior
extends EntityBehavior

## Boosts a zombie's movement speed and bite DPS permanently when its armor breaks.

var _speed_multiplier: float = 2.0
var _dps_multiplier: float = 2.0
var _armor_layer: String = "any"
var _enraged: bool = false


func on_spawn() -> void:
	_speed_multiplier = maxf(1.0, _param_float("speed_multiplier", 2.0))
	_dps_multiplier = maxf(1.0, _param_float("dps_multiplier", 2.0))
	_armor_layer = _param_string("armor_layer", "any").to_lower()
	_enraged = false


func on_armor_broken(armor_layer: String = "any") -> void:
	if _enraged:
		return
	if _armor_layer != "any" and armor_layer != _armor_layer:
		return
	_enraged = true
	var zombie: ZombieEntity = entity as ZombieEntity
	if zombie == null or zombie.is_dead:
		return
	zombie.apply_base_speed_multiplier(_speed_multiplier)
	zombie.dps_multiplier *= _dps_multiplier
	zombie.play_hit_flash()
