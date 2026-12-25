class_name PlantSpawnPotatoOnDamageBehavior
extends EntityBehavior

## Triggers potato blasts at configured HP damage stages (Potato-Nut: 500 dmg
## circular 1.0-cell blasts when crossing below 2/3 and 1/3 HP).

var _stage_ratios: Array[float] = [0.6667, 0.3333]
var _triggered: Array[bool] = []
var _explosion_damage: float = 500.0
var _explosion_radius_cells: float = 1.0


func on_spawn() -> void:
	var ratios: Array[float] = _param_float_array("stage_ratios", [0.6667, 0.3333])
	if not ratios.is_empty():
		_stage_ratios = ratios
	_explosion_damage = maxf(1.0, _param_float("explosion_damage", 500.0))
	_explosion_radius_cells = maxf(0.25, _param_float("explosion_radius_cells", 1.0))
	_triggered.resize(_stage_ratios.size())
	_triggered.fill(false)


func on_damaged(_amount: float, _damage_type: String) -> void:
	var plant: PlantEntity = entity as PlantEntity
	if plant == null or plant.is_dead or plant.max_hp <= 0.0 or sim_context == null:
		return
	var ratio: float = plant.current_hp / plant.max_hp
	for i: int in range(_stage_ratios.size()):
		if not _triggered[i] and ratio <= _stage_ratios[i]:
			_triggered[i] = true
			sim_context.trigger_explosion(
				plant,
				plant.pos_cell,
				LaneSimulator.Faction.HOSTILE,
				_explosion_damage,
				_explosion_radius_cells,
				1,
				false,
				"potato_explode",
				false,
				false
			)
