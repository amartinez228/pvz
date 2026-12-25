class_name PlantDefensiveWallBehavior
extends EntityBehavior

## Updates crack/damage visual stages for high-HP defensive barriers (Wall-nut,
## Pea-Nut, Cherry-Nut, Potato-Nut, Sun-Nut) and supports optional explosion resist / thorns.

var _stage_ratios: Array[float] = [0.6667, 0.3333]
var _thorns_damage: float = 0.0
var _explosion_resist_ratio: float = 0.0
var _last_stage: int = 0


func on_spawn() -> void:
	var ratios: Array[float] = _param_float_array("damage_stage_ratios", [0.6667, 0.3333])
	if not ratios.is_empty():
		_stage_ratios = ratios
	_thorns_damage = maxf(0.0, _param_float("thorns_damage", 0.0))
	_explosion_resist_ratio = clampf(_param_float("explosion_resist_ratio", 0.0), 0.0, 1.0)
	_last_stage = -1
	_sync_damage_stage()


func on_before_damage(dmg_ctx: DamageContext) -> void:
	if _explosion_resist_ratio > 0.0 and dmg_ctx.damage_type.contains("explode"):
		dmg_ctx.amount *= (1.0 - _explosion_resist_ratio)


func on_damaged(_amount: float, damage_type: String) -> void:
	_sync_damage_stage()
	if _thorns_damage > 0.0 and damage_type == "bite" and sim_context != null:
		var plant: PlantEntity = entity as PlantEntity
		if plant != null and not plant.is_dead:
			var units: Array[Dictionary] = sim_context.get_units_in_lane(plant.lane, LaneSimulator.Faction.HOSTILE)
			for u: Dictionary in units:
				var pos_raw: Variant = u.get("position", Vector2.ZERO)
				if pos_raw is Vector2 and absf((pos_raw as Vector2).x - plant.pos_cell.x) <= 0.75:
					var uid_raw: Variant = u.get("id", -1)
					if uid_raw is int:
						var uid: int = uid_raw
						if uid > 0:
							sim_context.apply_direct_damage(uid, _thorns_damage, "thorns", plant.entity_id, false, false)


func _sync_damage_stage() -> void:
	var plant: PlantEntity = entity as PlantEntity
	if plant == null or plant.max_hp <= 0.0:
		return
	var ratio: float = clampf(plant.current_hp / plant.max_hp, 0.0, 1.0)
	var stage: int = 0
	for i: int in range(_stage_ratios.size()):
		if ratio <= _stage_ratios[i]:
			stage = i + 1
	if stage != _last_stage:
		_last_stage = stage
		plant.set_damage_stage(stage)
