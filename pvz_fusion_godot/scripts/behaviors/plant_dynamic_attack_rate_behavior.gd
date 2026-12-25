class_name PlantDynamicAttackRateBehavior
extends EntityBehavior

## Scales a shooter plant's attack interval down toward min_attack_rate as zombies
## close inside trigger_range_cells (Pea-Mine: 1.5s -> 0.5s within 4.0 cells).

var _min_attack_rate: float = 0.5
var _trigger_range_cells: float = 4.0


func on_spawn() -> void:
	_min_attack_rate = maxf(0.1, _param_float("min_attack_rate", 0.5))
	_trigger_range_cells = maxf(0.5, _param_float("trigger_range_cells", 4.0))


func get_attack_rate_override(base_rate: float) -> float:
	var plant: PlantEntity = entity as PlantEntity
	if plant == null or sim_context == null or base_rate <= 0.0:
		return base_rate
	var nearest_dist: float = sim_context.get_nearest_target_distance(
		plant.pos_cell, LaneSimulator.Faction.ALLY, 1.0
	)
	if not is_finite(nearest_dist) or nearest_dist >= _trigger_range_cells:
		return base_rate
	var span: float = maxf(0.1, _trigger_range_cells - 0.5)
	var t: float = clampf((nearest_dist - 0.5) / span, 0.0, 1.0)
	return lerpf(minf(_min_attack_rate, base_rate), base_rate, t)
