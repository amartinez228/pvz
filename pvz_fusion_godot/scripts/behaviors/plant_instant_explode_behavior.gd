class_name PlantInstantExplodeBehavior
extends EntityBehavior

## Fuse-delayed 3x3 Chebyshev box explosion for instant explosives (Cherry Bomb, Sun-Bomb).

var _fuse_timer: float = 1.0
var _explosion_radius_cells: float = 1.5
var _explosion_damage: float = 1800.0
var _lane_span: int = 1
var _detonated: bool = false


func on_spawn() -> void:
	_fuse_timer = maxf(0.05, _param_float("fuse_delay", 1.0))
	_explosion_radius_cells = maxf(0.5, _param_float("explosion_radius_cells", 1.5))
	_explosion_damage = maxf(1.0, _param_float("explosion_damage", 1800.0))
	_lane_span = maxi(0, _param_int("lane_span", 1))
	_detonated = false
	var plant: PlantEntity = entity as PlantEntity
	if plant != null:
		plant.is_invulnerable = true
		plant.play_fuse_swell(_fuse_timer)


func on_before_damage(dmg_ctx: DamageContext) -> void:
	# Instant explosives complete their short fuse cleanly without being eaten mid-swell.
	dmg_ctx.cancel = true


func on_sim_tick(delta: float) -> void:
	var plant: PlantEntity = entity as PlantEntity
	if plant == null or plant.is_dead or _detonated or sim_context == null:
		return
	_fuse_timer -= delta
	if _fuse_timer <= 0.0:
		_detonated = true
		var is_sun_bomb: bool = plant.plant_data != null and plant.plant_data.has_behavior("sun_on_explode")
		var res: Dictionary = sim_context.trigger_explosion(
			plant,
			plant.pos_cell,
			LaneSimulator.Faction.HOSTILE,
			_explosion_damage,
			_explosion_radius_cells,
			_lane_span,
			true,
			"cherry_explode",
			true,
			is_sun_bomb
		)
		var hit_ids: Array[int] = _extract_int_array(res.get("hit_ids", []))
		var killed_ids: Array[int] = _extract_int_array(res.get("killed_ids", []))
		plant.notify_explosion_resolved(hit_ids, killed_ids)
		sim_context.remove_plant(plant.entity_id, "detonated")


static func _extract_int_array(raw: Variant) -> Array[int]:
	var out: Array[int] = []
	if raw is Array:
		var arr: Array = raw
		for i: int in range(arr.size()):
			var v: Variant = arr[i]
			if v is int:
				out.append(v)
	return out
