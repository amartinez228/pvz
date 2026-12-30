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
var iron_armor_hp: float = 0.0
var has_iron_armor: bool = false
var is_dead: bool = false
var is_invulnerable: bool = false
var behaviors: Array[EntityBehavior] = []
var rig: PlantRig = null

var _behaviors_root: Node = null
var _sim_context: SimContext = null
var _super_behavior: PlantFoodSuperBehavior = null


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
	iron_armor_hp = 0.0
	has_iron_armor = false
	is_dead = false
	is_invulnerable = false
	_sim_context = p_sim_ctx
	_super_behavior = null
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
	if _super_behavior != null and _super_behavior.is_barrage_active():
		_super_behavior.on_sim_tick(delta)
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
	cancel_plant_food_barrage()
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


func is_chewing() -> bool:
	var chomp: PlantChompBehavior = get_behavior_by_id("chomp_devour") as PlantChompBehavior
	return chomp != null and chomp.is_chewing()


func is_chomp_busy() -> bool:
	var chomp: PlantChompBehavior = get_behavior_by_id("chomp_devour") as PlantChompBehavior
	return chomp != null and chomp.is_busy()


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


func sync_armor(new_armor: float) -> void:
	iron_armor_hp = maxf(0.0, new_armor)
	var should_have_armor: bool = iron_armor_hp > 0.0
	if should_have_armor != has_iron_armor:
		set_iron_armor(should_have_armor)


func start_plant_food_barrage(
	projectile_id: String,
	shot_count: int,
	duration_sec: float,
	secondary_projectile_id: String = "",
	secondary_chance: float = 0.0
) -> void:
	if is_dead or _sim_context == null:
		return
	if _super_behavior == null:
		_super_behavior = PlantFoodSuperBehavior.new()
		_super_behavior.setup("plant_food_super", self, {}, _sim_context)
		if _behaviors_root != null:
			_behaviors_root.add_child(_super_behavior)
	_super_behavior.start_barrage(projectile_id, shot_count, duration_sec, secondary_projectile_id, secondary_chance)


func is_plant_food_barrage_active() -> bool:
	return _super_behavior != null and _super_behavior.is_barrage_active()


func cancel_plant_food_barrage() -> void:
	if _super_behavior != null:
		_super_behavior.cancel_barrage()


# ------------------------------------------------------------------------------
# One-Way Presentation Hooks -> PlantRig
# ------------------------------------------------------------------------------

func play_plant_pop() -> void:
	if rig != null:
		rig.play_plant_pop()


func play_produce_sun() -> void:
	if rig != null:
		rig.play_produce_sun()


func play_muzzle_flash() -> void:
	if rig != null:
		rig.play_muzzle_flash()


func play_shoot(attack_rate: float) -> void:
	if rig != null:
		rig.play_shoot(attack_rate)


func play_hit_flash() -> void:
	if rig != null:
		rig.play_hit_flash()


func play_fusion_birth() -> void:
	if rig != null:
		rig.play_fusion_birth()


func play_plant_food_burst() -> void:
	if rig != null:
		if rig.has_method(&"play_plant_food_burst"):
			rig.call(&"play_plant_food_burst")
		else:
			rig.play_fusion_birth()


func set_iron_armor(enabled: bool) -> void:
	has_iron_armor = enabled
	if rig != null and rig.has_method(&"set_iron_armor"):
		rig.call(&"set_iron_armor", enabled)


func set_damage_stage(stage: int) -> void:
	if rig != null:
		rig.set_damage_stage(stage)


func set_armed(armed: bool) -> void:
	if rig != null:
		rig.set_armed(armed)


func play_fuse_swell(duration: float) -> void:
	if rig != null:
		rig.play_fuse_swell(duration)


func play_chomp_bite() -> void:
	if rig != null:
		rig.play_chomp_bite()


func set_chewing(chewing: bool) -> void:
	if rig != null:
		rig.set_chewing(chewing)


func play_chomp_swallow() -> void:
	if rig != null:
		rig.play_chomp_swallow()
