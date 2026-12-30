class_name ZombieArmorAbsorbBehavior
extends EntityBehavior

## Manages headgear/armor crack stages (Conehead, Buckethead, Wall-nut Zombie,
## Cherry-Nut Zombie), armor break notification, and cherry_damage_mult (0.5x on Cherry-Nut Zombie).

var _armor_stage_ratios: Array[float] = [0.6667, 0.3333]
var _blocks_chill: bool = false
var _blocks_splash: bool = false
var _cherry_damage_mult: float = 1.0
var _last_stage: int = 0
var _was_broken: bool = false


func on_spawn() -> void:
	var ratios: Array[float] = _param_float_array("armor_stage_ratios", [0.6667, 0.3333])
	if not ratios.is_empty():
		_armor_stage_ratios = ratios
	_blocks_chill = _param_bool("blocks_chill", false)
	_blocks_splash = _param_bool("blocks_splash", false)
	_cherry_damage_mult = clampf(_param_float("cherry_damage_mult", 1.0), 0.0, 10.0)
	_last_stage = 0
	_was_broken = false
	var zombie: ZombieEntity = entity as ZombieEntity
	if zombie != null:
		zombie.blocks_chill_while_armored = _blocks_chill
		_was_broken = zombie.max_armor_hp <= 0.0
		zombie.set_armor_stage(0, _was_broken)


func on_before_damage(dmg_ctx: DamageContext) -> void:
	if dmg_ctx.damage_type == "cherry_explode" and _cherry_damage_mult != 1.0:
		dmg_ctx.amount *= _cherry_damage_mult
	if _blocks_splash and dmg_ctx.damage_type == "splash":
		var zombie: ZombieEntity = entity as ZombieEntity
		if zombie != null and zombie.armor_hp > 0.0:
			dmg_ctx.cancel = true


func on_damaged(_amount: float, _damage_type: String) -> void:
	var zombie: ZombieEntity = entity as ZombieEntity
	if zombie == null or zombie.max_armor_hp <= 0.0:
		return
	var broken_now: bool = zombie.armor_hp <= 0.0
	var stage: int = 0
	if broken_now:
		stage = _armor_stage_ratios.size()
	else:
		var ratio: float = clampf(zombie.armor_hp / zombie.max_armor_hp, 0.0, 1.0)
		for i: int in range(_armor_stage_ratios.size()):
			if ratio <= _armor_stage_ratios[i]:
				stage = i + 1
	if stage != _last_stage or broken_now != _was_broken:
		var just_broke: bool = broken_now and not _was_broken
		_last_stage = stage
		_was_broken = broken_now
		zombie.set_armor_stage(stage, broken_now)
		if just_broke:
			zombie.notify_armor_broken("first")
