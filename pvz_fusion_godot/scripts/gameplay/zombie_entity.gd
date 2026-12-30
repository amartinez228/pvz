class_name ZombieEntity
extends Node2D

## Thin gameplay shell for a standard or PvZ Fusion hybrid zombie.
## Runtime mechanics are composed dynamically from ZombieData.abilities via BehaviorFactory.
## Presentation is delegated strictly one-way to ZombieRig.

var entity_id: int = -1
var zombie_data: ZombieData = null
var wave_index: int = 1
var lane: int = 0
var pos_cell: Vector2 = Vector2.ZERO
var current_hp: float = 270.0
var max_hp: float = 270.0
var armor_hp: float = 0.0
var max_armor_hp: float = 0.0
var second_armor_hp: float = 0.0
var max_second_armor_hp: float = 0.0

var base_move_speed: float = 0.1256
var origin_speed_scale: float = 1.0
var ability_speed_mult: float = 1.0
var slow_factor: float = 1.0
var slow_timer: float = 0.0
var dps_multiplier: float = 1.0
var blocks_chill_while_armored: bool = false

var is_eating: bool = false
var is_vaulting: bool = false
var is_dead: bool = false
var has_plant_food: bool = false
var behaviors: Array[EntityBehavior] = []
var rig: ZombieRig = null

var _behaviors_root: Node = null
var _sim_context: SimContext = null
var _last_limb_stage: int = 0


func setup(
	p_entity_id: int,
	p_data: ZombieData,
	p_wave_index: int,
	p_lane: int,
	p_pos_cell: Vector2,
	p_world_pos: Vector2,
	p_origin_speed_scale: float,
	p_sim_ctx: SimContext
) -> void:
	entity_id = p_entity_id
	zombie_data = p_data
	wave_index = p_wave_index
	lane = p_lane
	pos_cell = p_pos_cell
	max_hp = maxf(1.0, p_data.max_hp)
	current_hp = max_hp
	max_armor_hp = maxf(0.0, p_data.armor_hp)
	armor_hp = max_armor_hp
	max_second_armor_hp = maxf(0.0, p_data.second_armor_hp)
	second_armor_hp = max_second_armor_hp
	base_move_speed = maxf(0.0, p_data.move_speed)
	origin_speed_scale = clampf(p_origin_speed_scale, 0.5, 2.0)
	ability_speed_mult = 1.0
	slow_factor = 1.0
	slow_timer = 0.0
	dps_multiplier = 1.0
	is_eating = false
	is_vaulting = false
	is_dead = false
	has_plant_food = false
	_last_limb_stage = 0
	_sim_context = p_sim_ctx
	position = p_world_pos
	name = "Zombie_%s_%d" % [p_data.id, p_entity_id]

	rig = ZombieRig.new()
	rig.name = "Rig"
	add_child(rig)
	rig.setup(p_data)
	rig.set_walking(true, get_effective_move_speed_scale())

	_behaviors_root = Node.new()
	_behaviors_root.name = "Abilities"
	add_child(_behaviors_root)

	behaviors.clear()
	for ab_id: String in p_data.abilities:
		var comp: EntityBehavior = BehaviorFactory.create_zombie_ability(ab_id)
		if comp == null:
			continue
		var params: Dictionary = {}
		var raw_params: Variant = p_data.ability_params.get(ab_id, null)
		if raw_params is Dictionary:
			params = raw_params
		comp.setup(ab_id, self, params, p_sim_ctx)
		_behaviors_root.add_child(comp)
		behaviors.append(comp)


func run_on_spawn() -> void:
	for b: EntityBehavior in behaviors:
		if is_dead:
			break
		b.on_spawn()


func tick_behaviors(delta: float) -> void:
	if is_dead:
		return
	if slow_timer > 0.0:
		slow_timer -= delta
		if slow_timer <= 0.0:
			slow_timer = 0.0
			slow_factor = 1.0
			_sync_sim_speed()
	for b: EntityBehavior in behaviors:
		if is_dead:
			break
		b.on_sim_tick(delta)


func get_weighted_hp(second_armor_weight: float) -> float:
	if is_dead:
		return 0.0
	return maxf(0.0, current_hp) + maxf(0.0, armor_hp) + second_armor_weight * maxf(0.0, second_armor_hp)


func get_effective_move_speed() -> float:
	return base_move_speed * origin_speed_scale * ability_speed_mult * slow_factor


func get_effective_move_speed_scale() -> float:
	return origin_speed_scale * ability_speed_mult * slow_factor


func get_effective_attack_speed_scale() -> float:
	return origin_speed_scale * slow_factor


func apply_base_speed_multiplier(mult: float) -> void:
	ability_speed_mult *= maxf(0.05, mult)
	_sync_sim_speed()


func apply_slow(factor: float, duration: float) -> void:
	if blocks_chill_while_armored and armor_hp > 0.0:
		return
	slow_factor = minf(slow_factor, clampf(factor, 0.1, 1.0))
	slow_timer = maxf(slow_timer, duration)
	_sync_sim_speed()


func _sync_sim_speed() -> void:
	if is_dead or is_vaulting or _sim_context == null or _sim_context.simulator == null:
		return
	_sim_context.simulator.set_unit_speed(entity_id, -get_effective_move_speed())
	if rig != null:
		rig.set_walking(not is_eating, get_effective_move_speed_scale())


func notify_before_damage(dmg_ctx: DamageContext) -> void:
	if is_dead:
		dmg_ctx.cancel = true
		return
	for b: EntityBehavior in behaviors:
		b.on_before_damage(dmg_ctx)


func sync_damage_state(new_hp: float, new_armor: float, new_second_armor: float, amount: float, damage_type: String) -> void:
	var prev_second: float = second_armor_hp
	current_hp = maxf(0.0, new_hp)
	armor_hp = maxf(0.0, new_armor)
	second_armor_hp = maxf(0.0, new_second_armor)
	if rig != null and not is_dead:
		rig.play_hit_flash()
	_sync_limb_stage()
	for b: EntityBehavior in behaviors:
		if is_dead:
			break
		b.on_damaged(amount, damage_type)
	if prev_second > 0.0 and second_armor_hp <= 0.0:
		set_second_armor_stage(2, true)
		notify_armor_broken("second")


func notify_armor_broken(armor_layer: String = "any") -> void:
	for b: EntityBehavior in behaviors:
		if is_dead:
			break
		b.on_armor_broken(armor_layer)


func notify_death(reason: String, ash_burned: bool = false) -> void:
	if reason == "killed":
		for b: EntityBehavior in behaviors:
			b.on_death(reason)
	if rig != null:
		rig.play_death(ash_burned)


func get_behavior_by_id(ability_id: String) -> EntityBehavior:
	for b: EntityBehavior in behaviors:
		if b.behavior_id == ability_id:
			return b
	return null


func _sync_limb_stage() -> void:
	if zombie_data == null or max_hp <= 0.0:
		return
	var ratio: float = clampf(current_hp / max_hp, 0.0, 1.0)
	var stage: int = 0
	for i: int in range(zombie_data.limb_drop_thresholds.size()):
		if ratio <= zombie_data.limb_drop_thresholds[i]:
			stage = i + 1
	if stage != _last_limb_stage:
		_last_limb_stage = stage
		if rig != null:
			rig.set_limb_stage(stage)


# ------------------------------------------------------------------------------
# One-Way Presentation Hooks -> ZombieRig
# ------------------------------------------------------------------------------

func set_walking(walking: bool, speed_scale: float = 1.0) -> void:
	if rig != null:
		rig.set_walking(walking, speed_scale)


func set_eating(eating: bool) -> void:
	is_eating = eating
	if rig != null:
		rig.set_eating(eating)
		rig.set_walking(not eating and not is_vaulting, get_effective_move_speed_scale())


func play_bite_lunge() -> void:
	if rig != null:
		rig.play_bite_lunge()


func play_shoot() -> void:
	if rig != null:
		rig.play_shoot()


func play_vault(duration: float) -> void:
	if rig != null:
		rig.play_vault(duration)


func play_hit_flash() -> void:
	if rig != null:
		rig.play_hit_flash()


func set_armor_stage(stage: int, armor_broken: bool) -> void:
	if rig != null:
		rig.set_armor_stage(stage, armor_broken)


func set_second_armor_stage(stage: int, broken: bool) -> void:
	if rig != null and rig.has_method(&"set_second_armor_stage"):
		rig.call(&"set_second_armor_stage", stage, broken)


func set_has_plant_food(enabled: bool) -> void:
	has_plant_food = enabled
	if rig != null and rig.has_method(&"set_plant_food_glow"):
		rig.call(&"set_plant_food_glow", enabled)
