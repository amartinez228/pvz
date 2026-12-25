class_name PlantCherryHealBehavior
extends EntityBehavior

## Intercepts "cherry_explode" damage on Cherry-Nut and Super Cherry Shooter:
## grants cherry blast immunity and heals +heal_amount HP (e.g. +200 HP on Cherry-Nut).

var _heal_amount: float = 200.0
var _immune_to_cherry: bool = true


func on_spawn() -> void:
	_heal_amount = maxf(0.0, _param_float("heal_amount", 200.0))
	_immune_to_cherry = _param_bool("immune_to_cherry", true)


func on_before_damage(dmg_ctx: DamageContext) -> void:
	if dmg_ctx.damage_type != "cherry_explode":
		return
	if _immune_to_cherry:
		dmg_ctx.cancel = true
	var plant: PlantEntity = entity as PlantEntity
	if plant != null and not plant.is_dead and _heal_amount > 0.0 and sim_context != null:
		var healed: float = sim_context.heal_plant(plant.entity_id, _heal_amount)
		if healed > 0.0:
			plant.play_plant_pop()
