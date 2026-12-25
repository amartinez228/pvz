class_name PlantEntity
extends Node2D

## Thin gameplay shell for a planted base or fused hybrid plant.
## Runtime mechanics are composed dynamically from PlantData.behaviors via BehaviorFactory.
## Presentation is delegated strictly one-way to PlantRig.

var entity_id: int = -1
var plant_data: PlantData = null
var lane: int = 0
var col: int = 0
var pos_cell: Vector2 = Vector2.ZERO
var current_hp: float = 300.0
var max_hp: float = 300.0
var is_dead: bool = false
var is_invulnerable: bool = false
var behaviors: Array[EntityBehavior] = []
var rig: PlantRig = null

var _behaviors_root: Node = null


func setup(
	p_entity_id: int,
	p_data: PlantData,
	p_lane: int,
	p_col: int,
	p_pos_cell: Vector2,
	p_initial_hp: float,
	p_world_pos: Vector2,
	p_sim_ctx: SimContext
) -> void:
	entity_id = p_entity_id
	plant_data = p_data
	lane = p_lane
	col = p_col
	pos_cell = p_pos_cell
	max_hp = maxf(1.0, p_data.max_hp)
	current_hp = clampf(p_initial_hp, 1.0, max_hp)
	is_dead = false
	is_invulnerable = false
	position = p_world_pos
	name = "Plant_%s_%d" % [p_data.id, p_entity_id]

	rig = PlantRig.new()
	rig.name = "Rig"
	add_child(rig)
	rig.setup(p_data)

	_behaviors_root = Node.new()
	_behaviors_root.name = "Behaviors"
	add_child(_behaviors_root)

	behaviors.clear()
	for b_id: String in p_data.behaviors:
		var comp: EntityBehavior = BehaviorFactory.create_plant_behavior(b_id)
		if comp == null:
			continue
		var params: Dictionary = {}
		var raw_params: Variant = p_data.behavior_params.get(b_id, null)
		if raw_params is Dictionary:
			params = raw_params
		comp.setup(b_id, self, params, p_sim_ctx)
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
	for b: EntityBehavior in behaviors:
		if is_dead:
			break
		b.on_sim_tick(delta)


func notify_before_damage(dmg_ctx: DamageContext) -> void:
	if is_dead:
		dmg_ctx.cancel = true
		return
	for b: EntityBehavior in behaviors:
		b.on_before_damage(dmg_ctx)


func notify_damaged(amount: float, damage_type: String) -> void:
	if rig != null and not is_dead:
		rig.play_hit_flash()
	for b: EntityBehavior in behaviors:
		if is_dead:
			break
		b.on_damaged(amount, damage_type)


func notify_death(reason: String) -> void:
	if reason != "killed" and reason != "detonated":
		return
	for b: EntityBehavior in behaviors:
		b.on_death(reason)


func notify_explosion_resolved(hit_target_ids: Array[int], killed_target_ids: Array[int]) -> void:
	for b: EntityBehavior in behaviors:
		b.on_explosion_resolved(hit_target_ids, killed_target_ids)


func notify_projectile_hit_target(target_sim_id: int, projectile_id: String, hit_world_pos: Vector2) -> void:
	for b: EntityBehavior in behaviors:
		b.on_projectile_hit_target(target_sim_id, projectile_id, hit_world_pos)


func get_effective_attack_rate() -> float:
	if plant_data == null or plant_data.attack_rate <= 0.0:
		return 0.0
	var rate: float = plant_data.attack_rate
	for b: EntityBehavior in behaviors:
		rate = b.get_attack_rate_override(rate)
	return maxf(0.1, rate)


func get_behavior_by_id(behavior_id: String) -> EntityBehavior:
	for b: EntityBehavior in behaviors:
		if b.behavior_id == behavior_id:
			return b
	return null


func sync_hp(new_hp: float) -> void:
	current_hp = clampf(new_hp, 0.0, max_hp)
	var wall: PlantDefensiveWallBehavior = get_behavior_by_id("defensive_wall") as PlantDefensiveWallBehavior
	if wall != null:
		wall.on_damaged(0.0, "sync")


# ------------------------------------------------------------------------------
# One-Way Presentation Hooks -> PlantRig
# ------------------------------------------------------------------------------

func play_plant_pop() -> void:
	if rig != null:
		rig.play_plant_pop()


func play_shoot(attack_rate: float) -> void:
	if rig != null:
		rig.play_shoot(attack_rate)


func play_hit_flash() -> void:
	if rig != null:
		rig.play_hit_flash()


func play_fusion_birth() -> void:
	if rig != null:
		rig.play_fusion_birth()


func set_damage_stage(stage: int) -> void:
	if rig != null:
		rig.set_damage_stage(stage)


func set_armed(armed: bool) -> void:
	if rig != null:
		rig.set_armed(armed)


func play_fuse_swell(duration: float) -> void:
	if rig != null:
		rig.play_fuse_swell(duration)
