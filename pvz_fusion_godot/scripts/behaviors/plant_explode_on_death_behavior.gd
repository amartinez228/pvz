class_name PlantExplodeOnDeathBehavior
extends EntityBehavior

## Detonates when the plant dies in combat ("killed" or "detonated"), never when
## removed by "fused" or "shoveled". Used by Cherry-Nut, Potato-Nut, and Pea-Mine.

var _explosion_radius_cells: float = 1.5
var _explosion_damage: float = 1800.0
var _lane_span: int = 1


func on_spawn() -> void:
	_explosion_radius_cells = maxf(0.5, _param_float("explosion_radius_cells", 1.5))
	_explosion_damage = maxf(1.0, _param_float("explosion_damage", 1800.0))
	_lane_span = maxi(0, _param_int("lane_span", 1))


func on_death(reason: String) -> void:
	if reason != "killed" and reason != "detonated":
		return
	var plant: PlantEntity = entity as PlantEntity
	if plant == null or sim_context == null:
		return
	var is_cherry: bool = plant.plant_data != null and plant.plant_data.has_tag("cherry")
	var is_box: bool = _lane_span >= 1 and _explosion_radius_cells >= 1.4
	var dmg_type: String = "cherry_explode" if is_cherry else "potato_explode"
	sim_context.trigger_explosion(
		plant,
		plant.pos_cell,
		LaneSimulator.Faction.HOSTILE,
		_explosion_damage,
		_explosion_radius_cells,
		_lane_span,
		is_box,
		dmg_type,
		is_cherry,
		false
	)
