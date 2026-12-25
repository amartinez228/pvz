class_name ZombieEatPlantBehavior
extends EntityBehavior

## Authoritative discrete bite cadence driven by simulation fixed ticks:
## matches Phase 0 verified Zombie attack clip (bite_cycle_duration = 1.35s,
## bite_event_offsets = [0.3333, 1.1], bite_damage = 50.0 -> 74.07 base DPS @ 1.0x).

var _bite_damage: float = 50.0
var _bite_cycle_duration: float = 1.35
var _bite_event_offsets: Array[float] = [0.3333, 1.1]
var _cycle_time: float = 0.0
var _fired_in_cycle: Array[bool] = []
var _was_eating: bool = false


func on_spawn() -> void:
	_bite_damage = maxf(1.0, _param_float("bite_damage", 50.0))
	_bite_cycle_duration = maxf(0.1, _param_float("bite_cycle_duration", 1.35))
	var offsets: Array[float] = _param_float_array("bite_event_offsets", [])
	if not offsets.is_empty():
		_bite_event_offsets = offsets
	else:
		var interval: float = maxf(0.1, _param_float("bite_interval", 0.675))
		_bite_cycle_duration = interval
		_bite_event_offsets = [interval * 0.5]
	_cycle_time = 0.0
	_was_eating = false
	_reset_cycle_flags()


func _reset_cycle_flags() -> void:
	_fired_in_cycle.resize(_bite_event_offsets.size())
	_fired_in_cycle.fill(false)


func on_sim_tick(delta: float) -> void:
	var zombie: ZombieEntity = entity as ZombieEntity
	if zombie == null or zombie.is_dead or sim_context == null:
		return
	if zombie.is_vaulting:
		if _was_eating:
			_was_eating = false
			zombie.set_eating(false)
		return

	var blocker_id: int = sim_context.get_unit_blocker_id(zombie.entity_id)
	if blocker_id == -1:
		if _was_eating:
			_was_eating = false
			_cycle_time = 0.0
			_reset_cycle_flags()
			zombie.set_eating(false)
		return

	var plant_node: Node = sim_context.get_plant_by_sim_id(blocker_id)
	var plant: PlantEntity = plant_node as PlantEntity
	if plant == null or plant.is_dead:
		if _was_eating:
			_was_eating = false
			_cycle_time = 0.0
			_reset_cycle_flags()
			zombie.set_eating(false)
		return

	if not _was_eating:
		_was_eating = true
		_cycle_time = 0.0
		_reset_cycle_flags()
		zombie.set_eating(true)

	var step: float = delta * maxf(0.1, zombie.get_effective_attack_speed_scale())
	_cycle_time += step
	for i: int in range(_bite_event_offsets.size()):
		if not _fired_in_cycle[i] and _cycle_time >= _bite_event_offsets[i]:
			_fired_in_cycle[i] = true
			if not plant.is_dead:
				var dmg: float = _bite_damage * zombie.dps_multiplier
				sim_context.apply_direct_damage(plant.entity_id, dmg, "bite", zombie.entity_id, false, false)
				zombie.play_bite_lunge()
				sim_context.request_sfx("chomp")

	if _cycle_time >= _bite_cycle_duration:
		_cycle_time = fmod(_cycle_time, _bite_cycle_duration)
		_reset_cycle_flags()
