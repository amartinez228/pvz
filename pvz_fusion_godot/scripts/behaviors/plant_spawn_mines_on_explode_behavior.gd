class_name PlantSpawnMinesOnExplodeBehavior
extends EntityBehavior

## Spawns fast-arming Potato Mines across empty tiles in a 3x3 area after detonation
## (Cherry-Mine: spawns 5.0s Potato Mines across lane_span = 1).

var _mine_plant_id: String = "potato_mine"
var _arm_time: float = 5.0
var _lane_span: int = 1


func on_spawn() -> void:
	_mine_plant_id = _param_string("mine_plant_id", "potato_mine")
	_arm_time = maxf(0.0, _param_float("arm_time", 5.0))
	_lane_span = maxi(0, _param_int("lane_span", 1))


func on_explosion_resolved(_hit_target_ids: Array[int], _killed_target_ids: Array[int]) -> void:
	var plant: PlantEntity = entity as PlantEntity
	if plant == null or sim_context == null or _mine_plant_id.is_empty():
		return
	for d_lane: int in range(-_lane_span, _lane_span + 1):
		for d_col: int in range(-_lane_span, _lane_span + 1):
			var target_lane: int = plant.lane + d_lane
			var target_col: int = plant.col + d_col
			sim_context.spawn_free_plant(_mine_plant_id, target_lane, target_col, _arm_time)
