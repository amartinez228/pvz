class_name PlantRig
extends Node2D

## Modular PvZ2-styled cutout Node2D plant rig structured for drop-in upgrade
## to Skeleton2D + Polygon2D or Sprite2D textures without changing gameplay API.

const HIT_FLASH_SHADER: Shader = preload("res://assets/shaders/hit_flash.gdshader")
const FUSION_AURA_SHADER: Shader = preload("res://assets/shaders/fusion_aura.gdshader")
const HIT_FLASH_DURATION: float = 0.20
const SOFT_SHADOW_TEX_PATH: String = "res://assets/art/props/soft_shadow.png"
const BURIED_MINE_TEX_PATH: String = "res://assets/art/props/buried_mine.png"
const IRON_ARMOR_TEX_PATH: String = "res://assets/art/props/iron_armor.png"
const MUZZLE_FLASH_TEX_PATH: String = "res://assets/art/vfx/vfx_muzzle_flash.png"
const DIRT_CRUMBS_TEX_PATH: String = "res://assets/art/vfx/vfx_dirt_crumbs.png"
const PLANT_PARTS_DIR: String = "res://assets/art/parts/plants/"

const OUTLINE_GREEN: Color = Color(0.11, 0.24, 0.08, 1.0)
const OUTLINE_WARM: Color = Color(0.24, 0.14, 0.06, 1.0)
const OUTLINE_CRIMSON: Color = Color(0.28, 0.05, 0.08, 1.0)

var rig_root: Node2D = null
var shadow_node: Node2D = null
var aura_node: ColorRect = null
var body_pivot: Node2D = null
var base_leaves: Node2D = null
var stem_node: Node2D = null
var body_node: Node2D = null
var head_pivot: Node2D = null
var eyes_node: Node2D = null
var details_node: Node2D = null
var overlay_node: Node2D = null
var muzzle_marker: Marker2D = null
var fusion_aura_anchor: Marker2D = null
var vfx_anchor: Marker2D = null

var _plant_id: String = "peashooter"
var _is_hybrid: bool = false
var _tier: int = 0
var _hit_material: ShaderMaterial = null
var _aura_material: ShaderMaterial = null
var _ghost_material: ShaderMaterial = null
var _flash_timer: float = 0.0
var _idle_time: float = 0.0
var _idle_phase: float = 0.0
var _damage_stage: int = 0
var _is_armed: bool = true
var _is_landmine: bool = false
var _is_chewing: bool = false
var _is_ghost: bool = false
var _is_swelling: bool = false
var _swell_elapsed: float = 0.0
var _swell_duration: float = 1.0
var _active_tween: Tween = null
var _shoot_tween: Tween = null

var _crack_stage_1: Node2D = null
var _crack_stage_2: Node2D = null
var _eyes_healthy: Node2D = null
var _eyes_stage_1: Node2D = null
var _eyes_stage_2: Node2D = null
var _buried_group: Node2D = null
var _armed_group: Node2D = null
var _antenna_bulb: Polygon2D = null
var _snout_node: Node2D = null
var _halo_petals: Node2D = null
var _main_sprite: Sprite2D = null
var _using_painted_sprite: bool = false
var _using_articulated_puppet: bool = false
var _using_blender_atlas: bool = false
var _blender_atlas: BlenderCharacterAtlas = null
var _blender_sprite: AnimatedSprite2D = null
var _blender_display_scale: float = 1.0
var _blender_default_action: StringName = &"Idle"
var _head_base_pos: Vector2 = Vector2.ZERO
var _blink_timer: float = 2.8
var _blink_pulse: float = 0.0
var _blink_lids: Node2D = null
var _painted_tex_healthy: Texture2D = null
var _painted_tex_dmg1: Texture2D = null
var _painted_tex_dmg2: Texture2D = null
var _iron_armor_node: Node2D = null
var _has_iron_armor: bool = false
var _fusion_flash_timer: float = 0.0
var _plant_food_flash_timer: float = 0.0
var _sun_glow_timer: float = 0.0
var _chew_shudder_timer: float = 0.0
var _leaf_ripple_impulse: float = 0.0
var _muzzle_flash_sprite: Sprite2D = null
var _muzzle_flash_timer: float = 0.0
var _crumb_burst_sprite: Sprite2D = null
var _crumb_burst_timer: float = 0.0
var _crumb_burst_origin: Vector2 = Vector2.ZERO
var _crumb_burst_rise: float = 0.0


func _init() -> void:
	_idle_phase = fmod(float(get_instance_id() % 997) * 0.37, TAU)
	_ensure_skeleton_nodes()


func _ready() -> void:
	_ensure_skeleton_nodes()


func setup(plant_data: PlantData) -> void:
	_ensure_skeleton_nodes()
	_kill_all_tweens()
	_clear_visual_layers()

	_damage_stage = 0
	_is_swelling = false
	_swell_elapsed = 0.0
	_flash_timer = 0.0
	_fusion_flash_timer = 0.0
	_plant_food_flash_timer = 0.0
	_sun_glow_timer = 0.0
	_chew_shudder_timer = 0.0
	_leaf_ripple_impulse = 0.0
	_muzzle_flash_timer = 0.0
	_crumb_burst_timer = 0.0
	_is_landmine = false
	_is_armed = true
	_is_chewing = false
	_is_ghost = false
	_has_iron_armor = false
	_crack_stage_1 = null
	_crack_stage_2 = null
	_eyes_healthy = null
	_eyes_stage_1 = null
	_eyes_stage_2 = null
	_buried_group = null
	_armed_group = null
	_antenna_bulb = null
	_snout_node = null
	_halo_petals = null
	_main_sprite = null
	_using_painted_sprite = false
	_using_articulated_puppet = false
	_using_blender_atlas = false
	_blender_atlas = null
	_blender_sprite = null
	_blender_display_scale = 1.0
	_blender_default_action = &"Idle"
	_head_base_pos = Vector2.ZERO
	_blink_timer = 2.0 + fmod(float(get_instance_id() % 311) * 0.013, 2.6)
	_blink_pulse = 0.0
	_blink_lids = null
	_painted_tex_healthy = null
	_painted_tex_dmg1 = null
	_painted_tex_dmg2 = null
	_iron_armor_node = null
	if _muzzle_flash_sprite != null:
		_muzzle_flash_sprite.visible = false
	if _crumb_burst_sprite != null:
		_crumb_burst_sprite.visible = false

	body_pivot.material = _hit_material
	body_pivot.modulate = Color.WHITE
	shadow_node.visible = true
	shadow_node.modulate = Color.WHITE
	shadow_node.scale = Vector2.ONE

	if plant_data != null:
		_plant_id = plant_data.id
		_is_hybrid = plant_data.is_hybrid
		_tier = plant_data.tier
		_is_landmine = plant_data.has_behavior("armed_landmine")
	else:
		_plant_id = "peashooter"
		_is_hybrid = false
		_tier = 0

	_configure_hybrid_aura()
	if not _try_build_blender_plant(_plant_id, plant_data):
		if not _try_build_articulated_painted_plant(_plant_id, plant_data):
			if not _try_build_painted_plant(_plant_id, plant_data):
				_build_plant_artwork(_plant_id, plant_data)
	if not _using_blender_atlas:
		_build_painted_blink_lids(_plant_id)
	# Keep eyes, highlights/crests, and damage crack overlays layered above head silhouettes.
	head_pivot.move_child(eyes_node, head_pivot.get_child_count() - 1)
	head_pivot.move_child(details_node, head_pivot.get_child_count() - 1)
	head_pivot.move_child(overlay_node, head_pivot.get_child_count() - 1)
	_apply_parent_material_recursive(body_pivot)
	_update_shader_uniforms()

	if _is_landmine:
		var start_armed: bool = (_plant_id == "cherry_mine")
		set_armed(start_armed)


func is_articulated_puppet() -> bool:
	return _using_articulated_puppet


func is_blender_atlas() -> bool:
	return _using_blender_atlas


func get_blender_sprite() -> AnimatedSprite2D:
	return _blender_sprite


func play_plant_pop() -> void:
	_ensure_skeleton_nodes()
	if _using_blender_atlas:
		_play_blender_action(&"PlantPop", 1.0)
	if not is_inside_tree():
		if not _is_swelling:
			body_pivot.scale = Vector2.ONE
		return
	_leaf_ripple_impulse = 0.85
	_trigger_crumb_burst(Vector2(0.0, 28.0), -18.0, Color(0.96, 0.88, 0.78, 0.92))
	if _is_swelling:
		return
	_kill_active_tween()
	body_pivot.scale = Vector2(1.32, 0.64)
	_active_tween = create_tween()
	_active_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(body_pivot, "scale", Vector2(0.88, 1.16), 0.11)
	_active_tween.tween_property(body_pivot, "scale", Vector2(1.05, 0.95), 0.08)
	_active_tween.tween_property(body_pivot, "scale", Vector2.ONE, 0.09)


func play_produce_sun() -> void:
	_ensure_skeleton_nodes()
	_sun_glow_timer = 0.56
	_update_shader_uniforms()
	if _using_blender_atlas:
		_play_blender_action(&"ProduceSun", 1.0)
	if not is_inside_tree():
		return
	_kill_active_tween()
	_leaf_ripple_impulse = 0.65
	_active_tween = create_tween()
	# Authentic PvZ2 Sunflower cheerful puff-up + golden petal flare!
	_active_tween.tween_property(body_pivot, "scale", Vector2(1.18, 0.86), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if _halo_petals != null:
		_active_tween.parallel().tween_property(_halo_petals, "scale", Vector2(1.26, 1.26), 0.14)
	_active_tween.tween_property(body_pivot, "scale", Vector2(0.90, 1.18), 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _halo_petals != null:
		_active_tween.parallel().tween_property(_halo_petals, "scale", Vector2(1.06, 1.06), 0.15)
	_active_tween.tween_property(body_pivot, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _halo_petals != null:
		_active_tween.parallel().tween_property(_halo_petals, "scale", Vector2.ONE, 0.16)


func play_muzzle_flash() -> void:
	_ensure_skeleton_nodes()
	if _muzzle_flash_sprite == null or _muzzle_flash_sprite.texture == null:
		return
	_muzzle_flash_timer = 0.16
	_muzzle_flash_sprite.visible = true
	_muzzle_flash_sprite.position = muzzle_marker.position + Vector2(18.0, 2.0)
	_muzzle_flash_sprite.rotation = fmod(_idle_time * 13.7 + _idle_phase, TAU)
	_muzzle_flash_sprite.scale = Vector2(0.16, 0.16)
	var flash_tint: Color = Color(0.88, 1.0, 0.62, 1.0)
	if _plant_id == "cherry_shooter" or _plant_id == "super_cherry_shooter" or _plant_id == "double_cherry" or _plant_id == "cherry_gatling" or _plant_id == "cherry_pea_nut":
		flash_tint = Color(1.0, 0.45, 0.34, 1.0)
	elif _plant_id == "pea_sunflower" or _plant_id == "twin_sun_pea":
		flash_tint = Color(1.0, 0.94, 0.44, 1.0)
	elif _plant_id == "pea_nut" or _plant_id == "pea_mine":
		flash_tint = Color(0.96, 0.88, 0.56, 1.0)
	_muzzle_flash_sprite.modulate = flash_tint


func play_shoot(attack_rate: float) -> void:
	_ensure_skeleton_nodes()
	if _using_blender_atlas:
		var spd: float = 1.6 if (attack_rate > 0.0 and attack_rate < 0.45) else 1.0
		if _blender_atlas != null and _blender_atlas.has_action(&"BurstShoot"):
			_play_blender_action(&"BurstShoot", spd)
		else:
			_play_blender_action(&"Shoot", spd)
		_leaf_ripple_impulse = 1.0
		return
	if not is_inside_tree():
		return
	if _shoot_tween != null and _shoot_tween.is_valid():
		_shoot_tween.kill()
	# Classic 3-phase PvZ2 PopAnim firing synced to 0.3333s PlantShootBehavior windup:
	# 1) Cheek-puff anticipation pull-back -> 2) Forward spit lunge -> 3) Elastic follow-through wobble!
	var is_rapid: bool = attack_rate > 0.0 and attack_rate < 0.45
	var puff_dur: float = 0.05 if is_rapid else clampf(attack_rate * 0.16, 0.18, 0.26)
	var spit_dur: float = 0.05 if is_rapid else 0.08
	var recover_dur: float = 0.10 if is_rapid else 0.22
	var base_x: float = _head_base_pos.x
	var base_y: float = _head_base_pos.y
	head_pivot.position = _head_base_pos
	head_pivot.scale = Vector2.ONE
	if _snout_node != null:
		_snout_node.scale = Vector2.ONE
	_shoot_tween = create_tween()

	# Phase 1: Cheek-puff anticipation (head pulls back & inflates plump, stem arches back)
	_shoot_tween.tween_property(head_pivot, "position:x", base_x - (8.0 if is_rapid else 13.0), puff_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_shoot_tween.parallel().tween_property(head_pivot, "position:y", base_y - 3.0, puff_dur)
	_shoot_tween.parallel().tween_property(head_pivot, "scale", Vector2(0.82, 1.22), puff_dur)
	_shoot_tween.parallel().tween_property(head_pivot, "rotation", -0.14, puff_dur)
	if _using_articulated_puppet and stem_node != null:
		_shoot_tween.parallel().tween_property(stem_node, "rotation", -0.22, puff_dur)
	if _snout_node != null:
		_shoot_tween.parallel().tween_property(_snout_node, "scale", Vector2(0.84, 1.32), puff_dur)

	# Phase 2: Forward spit lunge (snaps forward right as projectile releases!)
	_shoot_tween.tween_callback(func() -> void:
		_leaf_ripple_impulse = 1.0
	)
	_shoot_tween.tween_property(head_pivot, "position:x", base_x + (11.0 if is_rapid else 15.0), spit_dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_shoot_tween.parallel().tween_property(head_pivot, "position:y", base_y + 2.5, spit_dur)
	_shoot_tween.parallel().tween_property(head_pivot, "scale", Vector2(1.25, 0.78), spit_dur)
	_shoot_tween.parallel().tween_property(head_pivot, "rotation", 0.12, spit_dur)
	if _using_articulated_puppet and stem_node != null:
		_shoot_tween.parallel().tween_property(stem_node, "rotation", 0.16, spit_dur)
	if _snout_node != null:
		_shoot_tween.parallel().tween_property(_snout_node, "scale", Vector2(1.36, 1.18), spit_dur)

	# Phase 3: Damped elastic follow-through settling back into organic groove
	_shoot_tween.tween_property(head_pivot, "position:x", base_x - 3.0, recover_dur * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_shoot_tween.parallel().tween_property(head_pivot, "position:y", base_y, recover_dur * 0.45)
	_shoot_tween.parallel().tween_property(head_pivot, "scale", Vector2(0.94, 1.07), recover_dur * 0.45)
	_shoot_tween.parallel().tween_property(head_pivot, "rotation", -0.04, recover_dur * 0.45)
	if _using_articulated_puppet and stem_node != null:
		_shoot_tween.parallel().tween_property(stem_node, "rotation", -0.05, recover_dur * 0.45)

	_shoot_tween.tween_property(head_pivot, "position:x", base_x, recover_dur * 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_shoot_tween.parallel().tween_property(head_pivot, "scale", Vector2.ONE, recover_dur * 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_shoot_tween.parallel().tween_property(head_pivot, "rotation", 0.0, recover_dur * 0.55)
	if _using_articulated_puppet and stem_node != null:
		_shoot_tween.parallel().tween_property(stem_node, "rotation", 0.0, recover_dur * 0.55)
	if _snout_node != null:
		_shoot_tween.parallel().tween_property(_snout_node, "scale", Vector2.ONE, recover_dur * 0.55)


func play_hit_flash() -> void:
	_flash_timer = HIT_FLASH_DURATION
	_chew_shudder_timer = 0.22
	_trigger_crumb_burst(Vector2(14.0, -14.0), -14.0, Color(0.96, 1.0, 0.86, 0.94))
	if _using_blender_atlas and _blender_sprite != null and not _is_swelling:
		var cur_anim: StringName = _blender_sprite.animation
		if cur_anim == _blender_default_action and cur_anim != &"Bite" and cur_anim != &"Swallow":
			_play_blender_action(&"Hit", 1.0)
	_update_shader_uniforms()


func play_fusion_birth() -> void:
	_ensure_skeleton_nodes()
	_fusion_flash_timer = 0.42
	_flash_timer = HIT_FLASH_DURATION
	_update_shader_uniforms()
	if not is_inside_tree():
		body_pivot.scale = Vector2.ONE
		return
	_kill_active_tween()
	body_pivot.scale = Vector2(0.35, 0.35)
	_active_tween = create_tween()
	_active_tween.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(body_pivot, "scale", Vector2(1.22, 1.22), 0.16)
	_active_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(body_pivot, "scale", Vector2.ONE, 0.28)


func set_iron_armor(enabled: bool) -> void:
	_ensure_skeleton_nodes()
	_has_iron_armor = enabled
	if enabled:
		if _iron_armor_node == null:
			_iron_armor_node = _build_iron_armor_overlay()
			overlay_node.add_child(_iron_armor_node)
			_apply_parent_material_recursive(_iron_armor_node)
		_iron_armor_node.visible = true
		if is_inside_tree():
			play_plant_pop()
	elif _iron_armor_node != null:
		_iron_armor_node.visible = false


func play_plant_food_burst() -> void:
	_ensure_skeleton_nodes()
	_plant_food_flash_timer = 0.55
	_flash_timer = HIT_FLASH_DURATION
	_update_shader_uniforms()
	if not is_inside_tree():
		body_pivot.scale = Vector2.ONE
		return
	_kill_active_tween()
	body_pivot.scale = Vector2(0.75, 1.32)
	_active_tween = create_tween()
	_active_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(body_pivot, "scale", Vector2(1.28, 1.28), 0.16)
	_active_tween.tween_property(body_pivot, "scale", Vector2(0.94, 1.08), 0.12)
	_active_tween.tween_property(body_pivot, "scale", Vector2.ONE, 0.18)


func set_damage_stage(stage: int) -> void:
	_damage_stage = clampi(stage, 0, 2)
	var swapped_painted_damage: bool = false
	if _using_painted_sprite and _main_sprite != null:
		if _damage_stage >= 2 and _painted_tex_dmg2 != null:
			_main_sprite.texture = _painted_tex_dmg2
			swapped_painted_damage = true
		elif _damage_stage == 1 and _painted_tex_dmg1 != null:
			_main_sprite.texture = _painted_tex_dmg1
			swapped_painted_damage = true
		elif _painted_tex_healthy != null:
			_main_sprite.texture = _painted_tex_healthy

	# Only show vector crack overlays when no dedicated painted damage expression replaced the texture.
	if _crack_stage_1 != null:
		_crack_stage_1.visible = (_damage_stage >= 1) and not swapped_painted_damage
	if _crack_stage_2 != null:
		_crack_stage_2.visible = (_damage_stage >= 2) and not swapped_painted_damage
	if _eyes_healthy != null:
		_eyes_healthy.visible = (_damage_stage == 0)
	if _eyes_stage_1 != null:
		_eyes_stage_1.visible = (_damage_stage == 1)
	if _eyes_stage_2 != null:
		_eyes_stage_2.visible = (_damage_stage >= 2)


func set_armed(is_armed: bool) -> void:
	var changed: bool = (_is_armed != is_armed)
	_is_armed = is_armed
	if _using_blender_atlas and _blender_atlas != null:
		if not is_armed:
			if _blender_atlas.has_action(&"Buried"):
				_blender_default_action = &"Buried"
				_play_blender_action(&"Buried", 1.0)
			elif _buried_group != null:
				_buried_group.visible = true
				if _blender_sprite != null:
					_blender_sprite.visible = false
		else:
			if _buried_group != null:
				_buried_group.visible = false
			if _blender_sprite != null:
				_blender_sprite.visible = true
			var armed_idle: StringName = &"ArmedIdle" if _blender_atlas.has_action(&"ArmedIdle") else &"Idle"
			_blender_default_action = armed_idle
			if changed and _blender_atlas.has_action(&"PopUp"):
				_play_blender_action(&"PopUp", 1.0)
			else:
				_play_blender_action(armed_idle, 1.0)
	if _buried_group != null and not _using_blender_atlas:
		_buried_group.visible = not is_armed
	if _armed_group != null:
		_armed_group.visible = is_armed
	if changed and is_armed and is_inside_tree():
		_kill_active_tween()
		_trigger_crumb_burst(Vector2(0.0, 26.0), -44.0, Color(0.95, 0.84, 0.72, 1.0))
		body_pivot.scale = Vector2(0.58, 1.48)
		_active_tween = create_tween()
		_active_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_active_tween.tween_property(body_pivot, "scale", Vector2(1.22, 0.78), 0.12)
		_active_tween.tween_property(body_pivot, "scale", Vector2(0.94, 1.07), 0.09)
		_active_tween.tween_property(body_pivot, "scale", Vector2.ONE, 0.10)


func play_fuse_swell(duration: float) -> void:
	_kill_active_tween()
	_is_swelling = true
	_swell_elapsed = 0.0
	_swell_duration = maxf(duration, 0.15)
	if _using_blender_atlas:
		_play_blender_action(&"FuseSwell", 1.0)


func play_chomp_bite() -> void:
	_ensure_skeleton_nodes()
	if _using_blender_atlas:
		_play_blender_action(&"Bite", 1.0)
	_leaf_ripple_impulse = 1.0
	if not is_inside_tree():
		return
	_kill_active_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(body_pivot, "scale", Vector2(0.86, 1.16), 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(body_pivot, "scale", Vector2(1.22, 0.84), 0.09).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(body_pivot, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func set_chewing(is_chewing: bool) -> void:
	_is_chewing = is_chewing
	if _using_blender_atlas and _blender_atlas != null:
		if is_chewing and _blender_atlas.has_action(&"Chew"):
			_blender_default_action = &"Chew"
			_play_blender_action(&"Chew", 1.0)
		else:
			_blender_default_action = &"Idle"
			if _blender_sprite != null and _blender_sprite.animation == &"Chew":
				_play_blender_action(&"Idle", 1.0)


func play_chomp_swallow() -> void:
	_ensure_skeleton_nodes()
	_is_chewing = false
	if _using_blender_atlas and _blender_atlas != null:
		_blender_default_action = &"Idle"
		if _blender_atlas.has_action(&"Swallow"):
			_play_blender_action(&"Swallow", 1.0)
		else:
			_play_blender_action(&"Idle", 1.0)
	if not is_inside_tree():
		return
	_kill_active_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(body_pivot, "scale", Vector2(0.88, 1.16), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(body_pivot, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func set_ghost_mode(enabled: bool, tint: Color = Color(1.0, 0.92, 0.35, 0.65)) -> void:
	_ensure_skeleton_nodes()
	_is_ghost = enabled
	shadow_node.visible = not enabled
	if enabled:
		if _ghost_material == null:
			_ghost_material = ShaderMaterial.new()
			_ghost_material.shader = FUSION_AURA_SHADER
			_ghost_material.set_shader_parameter(&"_Mode", 2)
			_ghost_material.set_shader_parameter(&"_PulseSpeed", 5.2)
			_ghost_material.set_shader_parameter(&"_Intensity", 1.25)
		_ghost_material.set_shader_parameter(&"_AuraColor", Color(tint.r, tint.g, tint.b, 1.0))
		_ghost_material.set_shader_parameter(&"_GhostAlpha", clampf(tint.a, 0.25, 0.92))
		body_pivot.material = _ghost_material
		aura_node.visible = true
	else:
		body_pivot.material = _hit_material
		_configure_hybrid_aura()
		_update_shader_uniforms()


func _process(delta: float) -> void:
	_idle_time += delta

	if _flash_timer > 0.0:
		_flash_timer = maxf(_flash_timer - delta, 0.0)
		_update_shader_uniforms()

	if _fusion_flash_timer > 0.0:
		_fusion_flash_timer = maxf(_fusion_flash_timer - delta, 0.0)
		_update_shader_uniforms()

	if _plant_food_flash_timer > 0.0:
		_plant_food_flash_timer = maxf(_plant_food_flash_timer - delta, 0.0)
		_update_shader_uniforms()

	if _sun_glow_timer > 0.0:
		_sun_glow_timer = maxf(_sun_glow_timer - delta, 0.0)
		_update_shader_uniforms()

	if _muzzle_flash_timer > 0.0 and _muzzle_flash_sprite != null:
		_muzzle_flash_timer = maxf(_muzzle_flash_timer - delta, 0.0)
		var mt: float = 1.0 - (_muzzle_flash_timer / 0.16)
		var m_sc: float = lerpf(0.18, 0.44, clampf(mt * 1.4, 0.0, 1.0))
		_muzzle_flash_sprite.scale = Vector2(m_sc, m_sc)
		_muzzle_flash_sprite.modulate.a = clampf(1.0 - mt * mt, 0.0, 1.0)
		if _muzzle_flash_timer <= 0.0:
			_muzzle_flash_sprite.visible = false

	if _crumb_burst_timer > 0.0 and _crumb_burst_sprite != null:
		_crumb_burst_timer = maxf(_crumb_burst_timer - delta, 0.0)
		var ct: float = 1.0 - (_crumb_burst_timer / 0.28)
		var c_sc: float = lerpf(0.16, 0.46, clampf(ct * 1.25, 0.0, 1.0))
		_crumb_burst_sprite.scale = Vector2(c_sc, c_sc)
		_crumb_burst_sprite.position = _crumb_burst_origin + Vector2(0.0, _crumb_burst_rise * ct + 26.0 * ct * ct)
		_crumb_burst_sprite.modulate.a = clampf(1.0 - ct * ct, 0.0, 1.0)
		if _crumb_burst_timer <= 0.0:
			_crumb_burst_sprite.visible = false

	if _is_swelling:
		_swell_elapsed += delta
		var progress: float = clampf(_swell_elapsed / _swell_duration, 0.0, 1.0)
		var pulse_wave: float = sin(_idle_time * (28.0 + progress * 22.0))
		var swell: float = 1.0 + progress * 0.46 + pulse_wave * (0.05 + progress * 0.07)
		body_pivot.scale = Vector2(swell * (1.0 + 0.08 * pulse_wave), swell * (1.0 - 0.08 * pulse_wave))
		body_pivot.position = Vector2(sin(_idle_time * 66.0) * (2.5 + progress * 7.5), 42.0 + cos(_idle_time * 58.0) * (1.8 + progress * 3.5))
		if not _is_ghost and _hit_material != null:
			var heat: float = 1.0 + progress * 1.65 + 0.42 * sin(_idle_time * 32.0)
			_hit_material.set_shader_parameter(&"_Brightness", clampf(heat, 1.0, 3.4))
			_hit_material.set_shader_parameter(&"_FlashMix", clampf(progress * 0.42, 0.0, 0.52))
		return

	# Chew shudder impulse when bitten by zombies (tactile Wall-nut / plant crunch feedback!)
	var shudder_x: float = 0.0
	if _chew_shudder_timer > 0.0:
		_chew_shudder_timer = maxf(_chew_shudder_timer - delta, 0.0)
		var st: float = _chew_shudder_timer / 0.22
		shudder_x = sin(_idle_time * 68.0) * 4.2 * st

	# Grounded base-leaf ripple impulse on spit / plant pop
	if _leaf_ripple_impulse > 0.0:
		_leaf_ripple_impulse = maxf(_leaf_ripple_impulse - delta * 4.2, 0.0)

	if _using_blender_atlas:
		if _blender_sprite != null:
			_blender_sprite.position.x = shudder_x
		if _iron_armor_node != null and _iron_armor_node.visible:
			var glint_b: float = 1.0 + maxf(0.0, sin(_idle_time * 2.6 + _idle_phase) - 0.72) * 0.85
			_iron_armor_node.modulate = Color(glint_b, glint_b, minf(glint_b * 1.04, 1.3), 1.0)
		return

	# Authentic PvZ2 organic figure-8 idle groove, stem-to-head follow-through lag, & painted eye blinks!
	_blink_timer -= delta
	if _blink_timer <= 0.0:
		_blink_timer = 2.9 + fmod(_idle_time * 1.43 + _idle_phase, 2.4)
		_blink_pulse = 0.14
	if _blink_pulse > 0.0:
		_blink_pulse = maxf(_blink_pulse - delta, 0.0)
	var blink_dip: float = sin((_blink_pulse / 0.14) * PI) if _blink_pulse > 0.0 else 0.0
	if _blink_lids != null:
		_blink_lids.visible = (_blink_pulse > 0.01) and (_damage_stage == 0 or not _plant_id.ends_with("_nut"))

	var sway_freq: float = 2.85
	if _plant_id == "wall_nut" or _plant_id.ends_with("_nut"):
		sway_freq = 1.65
	elif _plant_id == "sunflower" or _plant_id == "pea_sunflower":
		sway_freq = 3.15
	var w: float = _idle_time * sway_freq + _idle_phase
	var sway: float = sin(w)
	var bob: float = sin(w * 2.0 + 0.35)
	var head_lag_sway: float = sin(w - 0.58)
	var shoot_active: bool = (_shoot_tween != null and _shoot_tween.is_valid())

	var ripple_wave: float = sin(_leaf_ripple_impulse * PI * 2.0) * _leaf_ripple_impulse * 0.08
	base_leaves.scale = Vector2(1.0 + bob * 0.022 + ripple_wave, 1.0 - bob * 0.016 - ripple_wave * 0.6)

	if _using_articulated_puppet:
		var stem_rot: float = sway * 0.092 + sin(w * 2.0) * 0.016
		if not shoot_active:
			stem_node.rotation = stem_rot
			stem_node.scale = Vector2(1.0 - bob * 0.02, 1.0 + bob * 0.032)
			var arc_x: float = sin(stem_rot) * 44.0 + shudder_x
			var arc_y: float = (1.0 - cos(stem_rot)) * 18.0 + bob * 2.4 + blink_dip * 1.4
			head_pivot.position = _head_base_pos + Vector2(arc_x, arc_y)
			head_pivot.scale = Vector2(1.0 + bob * 0.028, 1.0 - bob * 0.028)
			head_pivot.rotation = head_lag_sway * 0.088
	else:
		var buried_wiggle: float = 0.0
		if _is_landmine and not _is_armed:
			var burst_gate: float = maxf(0.0, sin(_idle_time * 1.3 + _idle_phase) - 0.55) * 2.2
			buried_wiggle = sin(_idle_time * 22.0) * 0.06 * burst_gate
		head_pivot.rotation = head_lag_sway * (0.048 if not _is_landmine else 0.028) + buried_wiggle
		if _using_painted_sprite:
			head_pivot.position = _head_base_pos + Vector2(shudder_x + sway * 1.6, bob * 1.8)
			if not shoot_active:
				head_pivot.scale = Vector2(1.0 + bob * 0.032, 1.0 - bob * 0.032)
		else:
			head_pivot.position = Vector2(shudder_x, bob * 2.0)
			body_node.scale = Vector2(1.0 + bob * 0.026, 1.0 - bob * 0.026)

	if _halo_petals != null and (_active_tween == null or not _active_tween.is_valid()):
		_halo_petals.rotation = sin(_idle_time * 2.1 + _idle_phase) * 0.13
		var petal_sc: float = 1.0 + sin(_idle_time * 3.8 + _idle_phase) * 0.055
		_halo_petals.scale = Vector2(petal_sc, petal_sc)

	if _iron_armor_node != null and _iron_armor_node.visible:
		var glint: float = 1.0 + maxf(0.0, sin(_idle_time * 2.6 + _idle_phase) - 0.72) * 0.85
		_iron_armor_node.modulate = Color(glint, glint, minf(glint * 1.04, 1.3), 1.0)

	if _antenna_bulb != null and _is_armed:
		var blink_speed: float = 12.0 if _plant_id == "cherry_mine" else 6.5
		var blink: float = 0.5 + 0.5 * sin(_idle_time * blink_speed)
		var base_col: Color = Color(1.0, 0.22, 0.16, 1.0)
		if _plant_id == "sun_mine":
			base_col = Color(1.0, 0.85, 0.18, 1.0)
		_antenna_bulb.color = base_col.lerp(Color(1.0, 0.98, 0.85, 1.0), blink * 0.65)


func _ensure_skeleton_nodes() -> void:
	if rig_root != null:
		return

	rig_root = Node2D.new()
	rig_root.name = "RigRoot"
	add_child(rig_root)

	shadow_node = Node2D.new()
	shadow_node.name = "Shadow"
	shadow_node.position = Vector2(0.0, 42.0)
	if ResourceLoader.exists(SOFT_SHADOW_TEX_PATH):
		var sh_res: Resource = ResourceLoader.load(SOFT_SHADOW_TEX_PATH)
		if sh_res is Texture2D:
			var sh_sprite: Sprite2D = Sprite2D.new()
			sh_sprite.name = "SoftShadowSprite"
			sh_sprite.texture = sh_res as Texture2D
			sh_sprite.scale = Vector2(0.68, 0.56)
			shadow_node.add_child(sh_sprite)
	if shadow_node.get_child_count() == 0:
		shadow_node.add_child(_make_ellipse_poly(Vector2.ZERO, 42.0, 14.0, Color(0.05, 0.16, 0.04, 0.36), 20))
	rig_root.add_child(shadow_node)

	_aura_material = ShaderMaterial.new()
	_aura_material.shader = FUSION_AURA_SHADER
	_aura_material.set_shader_parameter(&"_Mode", 1)
	_aura_material.set_shader_parameter(&"_AuraColor", Color(1.0, 0.86, 0.22, 0.88))
	_aura_material.set_shader_parameter(&"_CoreColor", Color(1.0, 0.99, 0.72, 1.0))
	_aura_material.set_shader_parameter(&"_PulseSpeed", 3.4)
	_aura_material.set_shader_parameter(&"_Intensity", 1.15)

	aura_node = ColorRect.new()
	aura_node.name = "AuraHalo"
	aura_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aura_node.position = Vector2(-66.0, -56.0)
	aura_node.size = Vector2(132.0, 132.0)
	aura_node.material = _aura_material
	aura_node.visible = false
	rig_root.add_child(aura_node)

	_hit_material = ShaderMaterial.new()
	_hit_material.shader = HIT_FLASH_SHADER

	body_pivot = Node2D.new()
	body_pivot.name = "BodyPivot"
	body_pivot.position = Vector2(0.0, 42.0)
	body_pivot.material = _hit_material
	rig_root.add_child(body_pivot)

	base_leaves = Node2D.new()
	base_leaves.name = "BaseLeaves"
	body_pivot.add_child(base_leaves)

	stem_node = Node2D.new()
	stem_node.name = "Stem"
	body_pivot.add_child(stem_node)

	body_node = Node2D.new()
	body_node.name = "Body"
	body_pivot.add_child(body_node)

	head_pivot = Node2D.new()
	head_pivot.name = "HeadPivot"
	body_pivot.add_child(head_pivot)

	eyes_node = Node2D.new()
	eyes_node.name = "Eyes"
	head_pivot.add_child(eyes_node)

	details_node = Node2D.new()
	details_node.name = "Details"
	head_pivot.add_child(details_node)

	overlay_node = Node2D.new()
	overlay_node.name = "Overlay"
	head_pivot.add_child(overlay_node)

	muzzle_marker = Marker2D.new()
	muzzle_marker.name = "MuzzleMarker"
	muzzle_marker.position = Vector2(44.0, -24.0)
	rig_root.add_child(muzzle_marker)

	fusion_aura_anchor = Marker2D.new()
	fusion_aura_anchor.name = "FusionAuraAnchor"
	fusion_aura_anchor.position = Vector2(0.0, 6.0)
	rig_root.add_child(fusion_aura_anchor)

	vfx_anchor = Marker2D.new()
	vfx_anchor.name = "VfxAnchor"
	vfx_anchor.position = Vector2(0.0, -14.0)
	rig_root.add_child(vfx_anchor)

	_muzzle_flash_sprite = Sprite2D.new()
	_muzzle_flash_sprite.name = "MuzzleFlashSprite"
	_muzzle_flash_sprite.z_index = 6
	_muzzle_flash_sprite.visible = false
	var mf_tex: Texture2D = _load_optional_texture(MUZZLE_FLASH_TEX_PATH)
	if mf_tex != null:
		_muzzle_flash_sprite.texture = mf_tex
	rig_root.add_child(_muzzle_flash_sprite)

	_crumb_burst_sprite = Sprite2D.new()
	_crumb_burst_sprite.name = "CrumbBurstSprite"
	_crumb_burst_sprite.z_index = 5
	_crumb_burst_sprite.visible = false
	var cb_tex: Texture2D = _load_optional_texture(DIRT_CRUMBS_TEX_PATH)
	if cb_tex != null:
		_crumb_burst_sprite.texture = cb_tex
	rig_root.add_child(_crumb_burst_sprite)


func _clear_visual_layers() -> void:
	for container: Node2D in [base_leaves, stem_node, body_node, eyes_node, details_node, overlay_node]:
		for child: Node in container.get_children():
			child.queue_free()
	for child: Node in head_pivot.get_children():
		if child != eyes_node and child != details_node and child != overlay_node:
			child.queue_free()
	body_pivot.position = Vector2(0.0, 42.0)
	body_pivot.scale = Vector2.ONE
	stem_node.position = Vector2.ZERO
	stem_node.rotation = 0.0
	stem_node.scale = Vector2.ONE
	head_pivot.position = Vector2.ZERO
	head_pivot.rotation = 0.0
	head_pivot.scale = Vector2.ONE


func _configure_hybrid_aura() -> void:
	if aura_node == null or _aura_material == null:
		return
	aura_node.visible = _is_hybrid or _tier >= 1
	if _tier >= 3:
		_aura_material.set_shader_parameter(&"_AuraColor", Color(1.0, 0.28, 0.14, 0.96))
		_aura_material.set_shader_parameter(&"_CoreColor", Color(1.0, 0.96, 0.52, 1.0))
		_aura_material.set_shader_parameter(&"_Intensity", 1.48)
		_aura_material.set_shader_parameter(&"_PulseSpeed", 5.4)
	elif _tier >= 2:
		_aura_material.set_shader_parameter(&"_AuraColor", Color(1.0, 0.42, 0.18, 0.92))
		_aura_material.set_shader_parameter(&"_CoreColor", Color(1.0, 0.96, 0.56, 1.0))
		_aura_material.set_shader_parameter(&"_Intensity", 1.38)
		_aura_material.set_shader_parameter(&"_PulseSpeed", 4.6)
	else:
		_aura_material.set_shader_parameter(&"_AuraColor", Color(1.0, 0.86, 0.22, 0.78))
		_aura_material.set_shader_parameter(&"_CoreColor", Color(1.0, 0.99, 0.74, 1.0))
		_aura_material.set_shader_parameter(&"_Intensity", 1.15)
		_aura_material.set_shader_parameter(&"_PulseSpeed", 3.2)


func _update_shader_uniforms() -> void:
	if _hit_material == null:
		return
	var brightness: float = 1.0
	var flash_mix: float = 0.0
	if _flash_timer > 0.0:
		brightness = clampf(15.0 * _flash_timer + 1.0, 1.0, 4.0)
		flash_mix = clampf((_flash_timer / HIT_FLASH_DURATION) * 0.42, 0.0, 0.45)
	if _plant_food_flash_timer > 0.0:
		var pt: float = _plant_food_flash_timer / 0.55
		brightness = maxf(brightness, 1.0 + pt * 2.1)
		_hit_material.set_shader_parameter(&"_TintColor", Color(0.55, 1.0, 0.65, 1.0).lerp(Color.WHITE, 1.0 - pt))
	elif _fusion_flash_timer > 0.0:
		var ft: float = _fusion_flash_timer / 0.42
		brightness = maxf(brightness, 1.0 + ft * 1.9)
		_hit_material.set_shader_parameter(&"_TintColor", Color(1.0, 0.96, 0.72, 1.0).lerp(Color.WHITE, 1.0 - ft))
	elif _sun_glow_timer > 0.0:
		var st: float = sin((_sun_glow_timer / 0.56) * PI)
		brightness = maxf(brightness, 1.0 + st * 1.25)
		_hit_material.set_shader_parameter(&"_TintColor", Color(1.0, 0.96, 0.62, 1.0).lerp(Color.WHITE, 1.0 - st))
	else:
		_hit_material.set_shader_parameter(&"_TintColor", Color.WHITE)
	_hit_material.set_shader_parameter(&"_Brightness", brightness)
	_hit_material.set_shader_parameter(&"_FlashMix", flash_mix)
	_hit_material.set_shader_parameter(&"_AshAmount", 0.0)


func _trigger_crumb_burst(origin_pos: Vector2, rise_px: float, tint: Color) -> void:
	if _crumb_burst_sprite == null or _crumb_burst_sprite.texture == null:
		return
	_crumb_burst_origin = origin_pos
	_crumb_burst_rise = rise_px
	_crumb_burst_timer = 0.28
	_crumb_burst_sprite.position = origin_pos
	_crumb_burst_sprite.rotation = fmod(_idle_time * 9.3 + _idle_phase, TAU)
	_crumb_burst_sprite.scale = Vector2(0.16, 0.16)
	_crumb_burst_sprite.modulate = tint
	_crumb_burst_sprite.visible = true


func _build_painted_blink_lids(plant_id: String) -> void:
	if not _using_painted_sprite:
		return
	var lid_color: Color
	var lash_color: Color = OUTLINE_GREEN
	var eye_specs: Array[Vector4] = []
	match plant_id:
		"peashooter":
			lid_color = Color(0.46, 0.84, 0.20, 1.0)
			lash_color = OUTLINE_GREEN
			eye_specs = [Vector4(13.0, -25.5, 9.5, 8.2)]
		"sunflower":
			lid_color = Color(0.55, 0.34, 0.15, 1.0)
			lash_color = OUTLINE_WARM
			eye_specs = [Vector4(-8.5, -24.5, 6.2, 6.8), Vector4(9.5, -24.5, 6.2, 6.8)]
		"pea_sunflower":
			lid_color = Color(0.56, 0.86, 0.22, 1.0)
			lash_color = OUTLINE_GREEN
			eye_specs = [Vector4(12.2, -24.8, 10.2, 8.6)]
		"cherry_shooter":
			lid_color = Color(0.84, 0.14, 0.24, 1.0)
			lash_color = OUTLINE_CRIMSON
			eye_specs = [Vector4(13.8, -16.8, 9.6, 5.8)]
		"wall_nut":
			lid_color = Color(0.75, 0.50, 0.25, 1.0)
			lash_color = OUTLINE_WARM
			eye_specs = [Vector4(-6.0, -78.5, 11.0, 11.5), Vector4(22.5, -78.5, 12.0, 11.8)]
		_:
			return

	_blink_lids = Node2D.new()
	_blink_lids.name = "PaintedBlinkLids"
	_blink_lids.visible = false
	eyes_node.add_child(_blink_lids)
	for spec: Vector4 in eye_specs:
		var c: Vector2 = Vector2(spec.x, spec.y)
		var rx: float = spec.z
		var ry: float = spec.w
		_add_ellipse_child(_blink_lids, c, rx, ry, lid_color, 14)
		var arc: PackedVector2Array = PackedVector2Array([
			c + Vector2(-rx * 0.82, 0.0),
			c + Vector2(-rx * 0.35, ry * 0.35),
			c + Vector2(rx * 0.35, ry * 0.35),
			c + Vector2(rx * 0.82, 0.0),
		])
		var lash: Line2D = Line2D.new()
		lash.points = arc
		lash.width = 2.8
		lash.default_color = lash_color
		lash.begin_cap_mode = Line2D.LINE_CAP_ROUND
		lash.end_cap_mode = Line2D.LINE_CAP_ROUND
		lash.joint_mode = Line2D.LINE_JOINT_ROUND
		lash.antialiased = true
		_blink_lids.add_child(lash)


func _kill_active_tween() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null


func _kill_all_tweens() -> void:
	_kill_active_tween()
	if _shoot_tween != null and _shoot_tween.is_valid():
		_shoot_tween.kill()
	_shoot_tween = null


func _apply_parent_material_recursive(node: Node) -> void:
	for child: Node in node.get_children():
		if child is CanvasItem:
			(child as CanvasItem).use_parent_material = true
		_apply_parent_material_recursive(child)


# ------------------------------------------------------------------------------
# Blender 5.3.1 Trimmed Sprite-Sheet Atlas Plant Builder (Zero-Jitter Pivot)
# ------------------------------------------------------------------------------

func _try_build_blender_plant(plant_id: String, plant_data: PlantData) -> bool:
	var atlas_data: BlenderCharacterAtlas = BlenderAtlasCache.get_character_atlas(plant_id)
	if atlas_data == null or atlas_data.sprite_frames == null:
		return false

	_using_blender_atlas = true
	_blender_atlas = atlas_data
	_blender_default_action = StringName(atlas_data.default_action)
	if not atlas_data.has_action(_blender_default_action):
		_blender_default_action = &"Idle"
	# Preserve authentic PvZ2 cell proportion (source 224px at 100ppu scaled cleanly to ~0.92x on 142x175 cell)
	var base_scale: float = 0.92 / maxf(atlas_data.runtime_scale, 0.25)
	if plant_id == "big_wall_nut" or plant_id == "super_sun_nut" or plant_id == "obsidian_wall_nut" or plant_id == "ultimate_sun_nut" or plant_id == "ultimate_chomper":
		base_scale = 0.98 / maxf(atlas_data.runtime_scale, 0.25)
	_blender_display_scale = base_scale

	_blender_sprite = AnimatedSprite2D.new()
	_blender_sprite.name = "BlenderAnimatedSprite"
	_blender_sprite.sprite_frames = atlas_data.sprite_frames
	_blender_sprite.centered = false
	_blender_sprite.offset = -atlas_data.pivot
	_blender_sprite.scale = Vector2(_blender_display_scale, _blender_display_scale)
	_blender_sprite.position = Vector2.ZERO
	_blender_sprite.use_parent_material = true
	_blender_sprite.frame_changed.connect(_on_blender_frame_changed)
	_blender_sprite.animation_finished.connect(_on_blender_animation_finished)
	body_node.add_child(_blender_sprite)

	# Build buried mound fallback for mine hybrids without a dedicated Buried Blender clip (e.g. pea_mine)
	if _is_landmine and not atlas_data.has_action(&"Buried"):
		_buried_group = Node2D.new()
		_buried_group.name = "BuriedState"
		_buried_group.visible = false
		head_pivot.add_child(_buried_group)
		var buried_tex: Texture2D = _load_optional_texture(BURIED_MINE_TEX_PATH)
		if buried_tex != null:
			var mound_sp: Sprite2D = Sprite2D.new()
			mound_sp.name = "BuriedMineSprite"
			mound_sp.texture = buried_tex
			var mound_scale: float = 96.0 / float(maxi(buried_tex.get_width(), buried_tex.get_height()))
			mound_sp.scale = Vector2(mound_scale, mound_scale)
			mound_sp.position = Vector2(0.0, -34.0)
			_buried_group.add_child(mound_sp)
		else:
			_add_outlined_ellipse(_buried_group, Vector2(0.0, -8.0), 42.0, 18.0, Color(0.44, 0.29, 0.16), OUTLINE_WARM, 3.0)
			_add_outlined_ellipse(_buried_group, Vector2(0.0, -24.0), 6.0, 6.0, Color(0.66, 0.22, 0.18), OUTLINE_WARM, 2.0)

	# Build damage crack overlays for defensive/nut species layered cleanly above _blender_sprite
	var is_defensive: bool = (plant_data != null and (plant_data.has_tag("defensive") or plant_data.has_tag("nut")))
	if is_defensive or plant_id.ends_with("_nut") or plant_id == "wall_nut":
		var crack_col: Color = OUTLINE_CRIMSON if plant_id.contains("cherry") else OUTLINE_WARM
		_crack_stage_1 = Node2D.new()
		_crack_stage_1.name = "CrackStage1"
		_crack_stage_1.visible = false
		overlay_node.add_child(_crack_stage_1)
		_add_crack_line(_crack_stage_1, PackedVector2Array([
			Vector2(-26.0, -82.0), Vector2(-15.0, -68.0), Vector2(-20.0, -54.0), Vector2(-10.0, -44.0),
		]), crack_col, 3.6)
		_add_crack_line(_crack_stage_1, PackedVector2Array([
			Vector2(22.0, -76.0), Vector2(15.0, -62.0), Vector2(24.0, -48.0),
		]), crack_col, 3.2)
		_crack_stage_2 = Node2D.new()
		_crack_stage_2.name = "CrackStage2"
		_crack_stage_2.visible = false
		overlay_node.add_child(_crack_stage_2)
		_add_crack_line(_crack_stage_2, PackedVector2Array([
			Vector2(-4.0, -104.0), Vector2(2.0, -82.0), Vector2(-12.0, -64.0), Vector2(-4.0, -34.0), Vector2(-14.0, -16.0),
		]), crack_col, 4.4)
		_add_crack_line(_crack_stage_2, PackedVector2Array([
			Vector2(28.0, -52.0), Vector2(14.0, -38.0), Vector2(24.0, -20.0),
		]), crack_col, 3.8)

	_play_blender_action(_blender_default_action, 1.0)
	_sync_blender_anchors()
	return true


func _play_blender_action(action_name: StringName, speed_scale: float = 1.0) -> void:
	if _blender_sprite == null or _blender_atlas == null:
		return
	var target: StringName = action_name
	if not _blender_atlas.has_action(target):
		target = _blender_default_action
		if not _blender_atlas.has_action(target):
			return
	_blender_sprite.speed_scale = maxf(0.1, speed_scale)
	_blender_sprite.play(target)
	_sync_blender_anchors()


func _on_blender_frame_changed() -> void:
	_sync_blender_anchors()


func _on_blender_animation_finished() -> void:
	if _blender_sprite == null or _blender_atlas == null:
		return
	if _is_swelling:
		return
	var cur: StringName = _blender_sprite.animation
	if not _blender_atlas.sprite_frames.get_animation_loop(cur):
		_play_blender_action(_blender_default_action, 1.0)


func _sync_blender_anchors() -> void:
	if _blender_sprite == null or _blender_atlas == null:
		return
	var aname: String = String(_blender_sprite.animation)
	var fidx: int = _blender_sprite.frame
	var muzzle_raw: Variant = _blender_atlas.get_anchor_offset(aname, fidx, "muzzle")
	if muzzle_raw is Vector2:
		var local_m: Vector2 = _blender_sprite.position + (muzzle_raw as Vector2) * _blender_display_scale
		muzzle_marker.position = body_pivot.position + Vector2(local_m.x * body_pivot.scale.x, local_m.y * body_pivot.scale.y)
	var vfx_raw: Variant = _blender_atlas.get_anchor_offset(aname, fidx, "vfx")
	if vfx_raw is Vector2:
		var local_v: Vector2 = _blender_sprite.position + (vfx_raw as Vector2) * _blender_display_scale
		vfx_anchor.position = body_pivot.position + Vector2(local_v.x * body_pivot.scale.x, local_v.y * body_pivot.scale.y)


# ------------------------------------------------------------------------------
# Articulated Multi-Part PopAnim Painted Plant Puppet Builder (Anchored Leaves)
# ------------------------------------------------------------------------------

func _try_build_articulated_painted_plant(plant_id: String, _plant_data: PlantData) -> bool:
	var head_file: String = ""
	var use_crimson_leaves: bool = false
	var add_sun_halo: bool = false
	var head_target_w: float = 88.0
	var head_offset: Vector2 = Vector2(8.0, -14.0)
	match plant_id:
		"peashooter":
			head_file = "head_peashooter.png"
			head_target_w = 88.0
			head_offset = Vector2(10.0, -14.0)
			muzzle_marker.position = Vector2(52.0, -34.0)
		"sunflower":
			head_file = "head_sunflower.png"
			add_sun_halo = true
			head_target_w = 92.0
			head_offset = Vector2(0.0, -18.0)
			muzzle_marker.position = Vector2(44.0, -32.0)
		"pea_sunflower":
			head_file = "head_pea_sunflower.png"
			add_sun_halo = true
			head_target_w = 98.0
			head_offset = Vector2(8.0, -16.0)
			muzzle_marker.position = Vector2(54.0, -34.0)
		"cherry_shooter":
			head_file = "head_cherry_shooter.png"
			use_crimson_leaves = true
			head_target_w = 94.0
			head_offset = Vector2(10.0, -16.0)
			muzzle_marker.position = Vector2(54.0, -34.0)
		"super_cherry_shooter":
			head_file = "head_super_cherry_shooter.png"
			use_crimson_leaves = true
			head_target_w = 112.0
			head_offset = Vector2(12.0, -18.0)
			muzzle_marker.position = Vector2(60.0, -36.0)
		"double_shooter":
			head_file = "head_double_shooter.png"
			head_target_w = 94.0
			head_offset = Vector2(10.0, -15.0)
			muzzle_marker.position = Vector2(54.0, -34.0)
		"gatling_pea":
			head_file = "head_gatling_pea.png"
			head_target_w = 104.0
			head_offset = Vector2(12.0, -18.0)
			muzzle_marker.position = Vector2(58.0, -34.0)
		"double_cherry":
			head_file = "head_double_cherry.png"
			use_crimson_leaves = true
			head_target_w = 96.0
			head_offset = Vector2(10.0, -16.0)
			muzzle_marker.position = Vector2(54.0, -34.0)
		"cherry_gatling":
			head_file = "head_cherry_gatling.png"
			use_crimson_leaves = true
			head_target_w = 114.0
			head_offset = Vector2(12.0, -20.0)
			muzzle_marker.position = Vector2(62.0, -34.0)
		_:
			return false

	var leaves_tex: Texture2D = _load_optional_texture(PLANT_PARTS_DIR + ("base_leaves_crimson.png" if use_crimson_leaves else "base_leaves_green.png"))
	var stem_tex: Texture2D = _load_optional_texture(PLANT_PARTS_DIR + "stem_green.png")
	var head_tex: Texture2D = _load_optional_texture(PLANT_PARTS_DIR + head_file)
	if leaves_tex == null or stem_tex == null or head_tex == null:
		return false

	_using_articulated_puppet = true
	_using_painted_sprite = true

	# 1. Grounded base leaves anchored strictly to grass (never lift or deform when head recoils!)
	var leaves_sp: Sprite2D = Sprite2D.new()
	leaves_sp.name = "BaseLeavesSprite"
	leaves_sp.texture = leaves_tex
	var leaf_sc: float = (98.0 if (plant_id == "super_cherry_shooter" or plant_id == "cherry_gatling") else 88.0) / maxf(float(leaves_tex.get_width()), 1.0)
	leaves_sp.scale = Vector2(leaf_sc, leaf_sc)
	leaves_sp.position = Vector2(0.0, -14.0)
	base_leaves.add_child(leaves_sp)

	# 2. Flexible green stem anchored at rosette center
	stem_node.position = Vector2(0.0, -14.0)
	var stem_sp: Sprite2D = Sprite2D.new()
	stem_sp.name = "StemSprite"
	stem_sp.texture = stem_tex
	var stem_sc: float = 54.0 / maxf(float(stem_tex.get_height()), 1.0)
	stem_sp.scale = Vector2(stem_sc, stem_sc)
	stem_sp.position = Vector2(-4.0, -24.0)
	stem_node.add_child(stem_sp)

	# 3. Articulated head mounted at stem tip
	_head_base_pos = Vector2(2.0, -64.0)
	head_pivot.position = _head_base_pos

	if add_sun_halo:
		var halo_tex: Texture2D = _load_optional_texture(PLANT_PARTS_DIR + "sun_petal_ring.png")
		if halo_tex != null:
			_halo_petals = Node2D.new()
			_halo_petals.name = "SunPetalHalo"
			_halo_petals.position = head_offset + Vector2(-4.0 if plant_id == "pea_sunflower" else 0.0, 0.0)
			var halo_sp: Sprite2D = Sprite2D.new()
			halo_sp.texture = halo_tex
			var h_sc: float = (head_target_w * 1.06) / maxf(float(halo_tex.get_width()), 1.0)
			halo_sp.scale = Vector2(h_sc, h_sc)
			halo_sp.modulate = Color(1.0, 0.98, 0.72, 0.52)
			_halo_petals.add_child(halo_sp)
			head_pivot.add_child(_halo_petals)

	_main_sprite = Sprite2D.new()
	_main_sprite.name = "HeadSprite"
	_main_sprite.texture = head_tex
	var head_sc: float = head_target_w / maxf(float(head_tex.get_width()), 1.0)
	_main_sprite.scale = Vector2(head_sc, head_sc)
	_main_sprite.position = head_offset
	head_pivot.add_child(_main_sprite)

	return true


# ------------------------------------------------------------------------------
# Studio-Painted PvZ2 Sprite Builder (with Cracks, Buried Mound & Iron Armor)
# ------------------------------------------------------------------------------

func _try_build_painted_plant(plant_id: String, plant_data: PlantData) -> bool:
	var tex_path: String = "res://assets/art/plants/%s.png" % plant_id
	if not ResourceLoader.exists(tex_path):
		return false
	var loaded: Resource = ResourceLoader.load(tex_path)
	if not (loaded is Texture2D):
		return false
	var tex: Texture2D = loaded as Texture2D
	if tex.get_width() <= 0 or tex.get_height() <= 0:
		return false

	_using_painted_sprite = true
	_painted_tex_healthy = tex
	_painted_tex_dmg1 = _load_optional_texture("res://assets/art/plants/%s_dmg1.png" % plant_id)
	_painted_tex_dmg2 = _load_optional_texture("res://assets/art/plants/%s_dmg2.png" % plant_id)

	var target_h: float = 132.0
	if plant_id == "super_cherry_shooter" or plant_id == "big_wall_nut" or plant_id == "super_sun_nut":
		target_h = 152.0
		muzzle_marker.position = Vector2(56.0, -26.0)
	elif plant_id == "cherry_pea_nut":
		target_h = 142.0
		muzzle_marker.position = Vector2(54.0, -18.0)
	elif plant_id == "twin_sunflower" or plant_id == "twin_sun_pea":
		target_h = 140.0
		muzzle_marker.position = Vector2(54.0, -28.0)
	elif plant_id == "potato_mine" or plant_id == "pea_mine" or plant_id == "sun_mine" or plant_id == "cherry_mine":
		target_h = 118.0
		muzzle_marker.position = Vector2(46.0, -8.0)
	elif plant_id == "wall_nut" or plant_id == "cherry_nut" or plant_id == "potato_nut" or plant_id == "sun_nut" or plant_id == "pea_nut":
		target_h = 136.0
		muzzle_marker.position = Vector2(50.0, -18.0)
	else:
		muzzle_marker.position = Vector2(48.0, -26.0)

	var scale_f: float = target_h / float(maxi(tex.get_width(), tex.get_height()))
	var sprite_parent: Node2D = head_pivot

	if _is_landmine:
		# Painted peeking dirt mound shown while unarmed; armed spud pops up when ready!
		_buried_group = Node2D.new()
		_buried_group.name = "BuriedState"
		_buried_group.visible = false
		head_pivot.add_child(_buried_group)
		var buried_tex: Texture2D = _load_optional_texture(BURIED_MINE_TEX_PATH)
		if buried_tex != null:
			var mound_sp: Sprite2D = Sprite2D.new()
			mound_sp.name = "BuriedMineSprite"
			mound_sp.texture = buried_tex
			var mound_scale: float = 96.0 / float(maxi(buried_tex.get_width(), buried_tex.get_height()))
			mound_sp.scale = Vector2(mound_scale, mound_scale)
			mound_sp.position = Vector2(0.0, -34.0)
			_buried_group.add_child(mound_sp)
		else:
			_add_outlined_ellipse(_buried_group, Vector2(0.0, -8.0), 42.0, 18.0, Color(0.44, 0.29, 0.16), OUTLINE_WARM, 3.0)
			_add_outlined_ellipse(_buried_group, Vector2(-18.0, -4.0), 15.0, 9.0, Color(0.52, 0.35, 0.20), OUTLINE_WARM, 2.2)
			_add_outlined_ellipse(_buried_group, Vector2(18.0, -3.0), 15.0, 9.0, Color(0.38, 0.24, 0.13), OUTLINE_WARM, 2.2)
			_add_outlined_ellipse(_buried_group, Vector2(0.0, -24.0), 6.0, 6.0, Color(0.66, 0.22, 0.18), OUTLINE_WARM, 2.0)
			_add_eye(_buried_group, Vector2(-8.0, -14.0), 4.8, 5.2, Vector2(1.0, 0.0), OUTLINE_WARM)
			_add_eye(_buried_group, Vector2(8.0, -14.0), 4.8, 5.2, Vector2(1.0, 0.0), OUTLINE_WARM)

		_armed_group = Node2D.new()
		_armed_group.name = "ArmedState"
		head_pivot.add_child(_armed_group)
		sprite_parent = _armed_group

	_main_sprite = Sprite2D.new()
	_main_sprite.name = "MainSprite"
	_main_sprite.texture = tex
	_main_sprite.centered = true
	_main_sprite.scale = Vector2(scale_f, scale_f)
	# Extracted PNGs are bottom-aligned with ~5% bottom pad -> shift up so feet rest on y = 0 of BodyPivot.
	_main_sprite.position = Vector2(0.0, -target_h * 0.44)
	sprite_parent.add_child(_main_sprite)

	# Build crisp dark damage crack overlays for defensive / nut species (stages 1 & 2).
	var is_defensive: bool = (plant_data != null and (plant_data.has_tag("defensive") or plant_data.has_tag("nut")))
	if is_defensive or plant_id.ends_with("_nut") or plant_id == "wall_nut":
		var crack_col: Color = OUTLINE_CRIMSON if plant_id == "cherry_nut" else OUTLINE_WARM
		_crack_stage_1 = Node2D.new()
		_crack_stage_1.name = "CrackStage1"
		_crack_stage_1.visible = false
		overlay_node.add_child(_crack_stage_1)
		_add_crack_line(_crack_stage_1, PackedVector2Array([
			Vector2(-26.0, -82.0), Vector2(-15.0, -68.0), Vector2(-20.0, -54.0), Vector2(-10.0, -44.0),
		]), crack_col, 3.6)
		_add_crack_line(_crack_stage_1, PackedVector2Array([
			Vector2(22.0, -76.0), Vector2(15.0, -62.0), Vector2(24.0, -48.0),
		]), crack_col, 3.2)

		_crack_stage_2 = Node2D.new()
		_crack_stage_2.name = "CrackStage2"
		_crack_stage_2.visible = false
		overlay_node.add_child(_crack_stage_2)
		_add_crack_line(_crack_stage_2, PackedVector2Array([
			Vector2(-4.0, -104.0), Vector2(2.0, -82.0), Vector2(-12.0, -64.0), Vector2(-4.0, -34.0), Vector2(-14.0, -16.0),
		]), crack_col, 4.4)
		_add_crack_line(_crack_stage_2, PackedVector2Array([
			Vector2(28.0, -52.0), Vector2(14.0, -38.0), Vector2(24.0, -20.0),
		]), crack_col, 3.8)
		_add_poly(_crack_stage_2, PackedVector2Array([
			Vector2(2.0, -108.0), Vector2(18.0, -98.0), Vector2(8.0, -88.0), Vector2(-4.0, -96.0),
		]), Color(crack_col.r, crack_col.g, crack_col.b, 0.85))

	return true


# ------------------------------------------------------------------------------
# Plant Artwork Builders (All 16 PvZ Fusion Species + Clean Tag-Driven Fallback)
# ------------------------------------------------------------------------------

func _build_plant_artwork(plant_id: String, plant_data: PlantData) -> void:
	match plant_id:
		"peashooter":
			_build_shooter_plant(Color(0.45, 0.87, 0.22), Color(0.28, 0.68, 0.14), Color(0.68, 0.97, 0.46), OUTLINE_GREEN, false, false, false)
		"sunflower":
			_build_sunflower_plant()
		"wall_nut":
			_build_nut_plant(Color(0.76, 0.52, 0.27), Color(0.92, 0.75, 0.48), OUTLINE_WARM, false, false, false, false)
		"potato_mine":
			_build_mine_plant(Color(0.78, 0.56, 0.31), Color(1.0, 0.22, 0.16), false, false, false)
		"cherry_bomb":
			_build_cherry_bomb_plant(false)
		"pea_sunflower":
			_build_shooter_plant(Color(0.60, 0.88, 0.22), Color(0.35, 0.68, 0.14), Color(1.0, 0.96, 0.52), OUTLINE_GREEN, true, false, false)
		"pea_nut":
			_build_nut_plant(Color(0.74, 0.52, 0.28), Color(0.90, 0.74, 0.46), OUTLINE_WARM, true, false, false, false)
		"cherry_shooter":
			_build_shooter_plant(Color(0.91, 0.18, 0.30), Color(0.62, 0.08, 0.16), Color(1.0, 0.62, 0.68), OUTLINE_CRIMSON, false, true, false)
		"cherry_nut":
			_build_nut_plant(Color(0.84, 0.16, 0.26), Color(1.0, 0.54, 0.56), OUTLINE_CRIMSON, false, true, false, false)
		"potato_nut":
			_build_nut_plant(Color(0.74, 0.53, 0.30), Color(0.89, 0.72, 0.48), OUTLINE_WARM, false, false, false, true)
		"sun_nut":
			_build_nut_plant(Color(0.88, 0.66, 0.24), Color(1.0, 0.90, 0.50), OUTLINE_WARM, false, false, true, false)
		"sun_bomb":
			_build_cherry_bomb_plant(true)
		"pea_mine":
			_build_mine_plant(Color(0.54, 0.82, 0.24), Color(1.0, 0.26, 0.18), true, false, false)
		"sun_mine":
			_build_mine_plant(Color(0.92, 0.72, 0.26), Color(1.0, 0.88, 0.20), false, true, false)
		"cherry_mine":
			_build_mine_plant(Color(0.88, 0.18, 0.28), Color(1.0, 0.22, 0.14), false, false, true)
		"super_cherry_shooter":
			_build_shooter_plant(Color(0.82, 0.10, 0.22), Color(0.52, 0.04, 0.12), Color(1.0, 0.72, 0.46), OUTLINE_CRIMSON, false, true, true)
		_:
			_build_fallback_plant(plant_data)


func _build_shooter_plant(
	head_col: Color,
	shade_col: Color,
	highlight_col: Color,
	outline_col: Color,
	with_sun_petals: bool,
	with_cherry_stems: bool,
	is_tier2_super: bool
) -> void:
	muzzle_marker.position = Vector2(54.0 if is_tier2_super else 46.0, -28.0)

	# Lush base leaves anchoring to grass.
	_add_leaf(base_leaves, Vector2(-24.0, -4.0), Vector2(26.0, 11.0), -0.30, Color(0.24, 0.66, 0.15), outline_col)
	_add_leaf(base_leaves, Vector2(24.0, -4.0), Vector2(26.0, 11.0), 0.28, Color(0.30, 0.74, 0.18), outline_col)
	_add_leaf(base_leaves, Vector2(-10.0, 2.0), Vector2(20.0, 9.0), 0.12, Color(0.34, 0.80, 0.20), outline_col)
	_add_leaf(base_leaves, Vector2(12.0, 2.0), Vector2(20.0, 9.0), -0.10, Color(0.28, 0.72, 0.16), outline_col)

	# Curved vibrant stem.
	var stem_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-7.0, -2.0), Vector2(-10.0, -26.0), Vector2(-4.0, -46.0),
		Vector2(6.0, -46.0), Vector2(3.0, -26.0), Vector2(7.0, -2.0),
	])
	_add_outlined_poly(stem_node, stem_pts, Color(0.32, 0.75, 0.18), outline_col, 3.0)
	_add_leaf(stem_node, Vector2(-18.0, -22.0), Vector2(15.0, 7.0), -0.55, Color(0.38, 0.82, 0.20), outline_col)

	var head_center: Vector2 = Vector2(-2.0, -68.0)
	var head_rx: float = 32.0 if is_tier2_super else 27.0
	var head_ry: float = 28.0 if is_tier2_super else 25.0

	if with_sun_petals:
		_halo_petals = Node2D.new()
		_halo_petals.position = head_center
		head_pivot.add_child(_halo_petals)
		_add_sun_petal_ring(_halo_petals, Vector2.ZERO, 33.0, 12, Color(1.0, 0.78, 0.12), Color(1.0, 0.92, 0.26), OUTLINE_WARM)

	# Rear leaf crest or twin cherry stems.
	if with_cherry_stems:
		var stem_a: PackedVector2Array = PackedVector2Array([
			Vector2(-6.0, -90.0), Vector2(-2.0, -112.0), Vector2(6.0, -116.0),
			Vector2(10.0, -112.0), Vector2(4.0, -90.0),
		])
		_add_outlined_poly(details_node, stem_a, Color(0.30, 0.76, 0.18), OUTLINE_GREEN, 2.5)
		_add_leaf(details_node, Vector2(14.0, -110.0), Vector2(15.0, 7.0), 0.35, Color(0.36, 0.84, 0.22), OUTLINE_GREEN)
		if is_tier2_super:
			# Secondary cherry lobe & golden Tier-2 crown flares!
			_add_outlined_ellipse(head_pivot, Vector2(-22.0, -76.0), 17.0, 16.0, shade_col, outline_col, 3.0)
			_add_outlined_ellipse(head_pivot, Vector2(-25.0, -82.0), 6.0, 4.0, highlight_col, Color(0, 0, 0, 0), 0.0)
			var crown_pts: PackedVector2Array = PackedVector2Array([
				Vector2(-20.0, -92.0), Vector2(-24.0, -108.0), Vector2(-10.0, -100.0),
				Vector2(0.0, -114.0), Vector2(10.0, -100.0), Vector2(22.0, -106.0), Vector2(16.0, -92.0),
			])
			_add_outlined_poly(details_node, crown_pts, Color(1.0, 0.84, 0.16), OUTLINE_WARM, 2.5)
	else:
		_add_leaf(head_pivot, Vector2(-32.0, -74.0), Vector2(16.0, 8.0), -0.45, shade_col, outline_col)

	# Main spherical head + shading + specular crescent.
	_add_outlined_ellipse(head_pivot, head_center, head_rx, head_ry, head_col, outline_col, 3.4)
	_add_ellipse_child(head_pivot, head_center + Vector2(-5.0, 8.0), head_rx * 0.78, head_ry * 0.56, Color(shade_col.r, shade_col.g, shade_col.b, 0.38))
	_add_ellipse_child(details_node, head_center + Vector2(-9.0, -11.0), head_rx * 0.36, head_ry * 0.22, Color(highlight_col.r, highlight_col.g, highlight_col.b, 0.72))

	# Snout / cannon barrel (animated separately on play_shoot).
	_snout_node = Node2D.new()
	_snout_node.name = "Snout"
	_snout_node.position = Vector2(22.0, -68.0)
	head_pivot.add_child(_snout_node)

	var barrel_len: float = 29.0 if is_tier2_super else 22.0
	var barrel_h: float = 16.0 if is_tier2_super else 13.0
	var barrel_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-6.0, -barrel_h * 0.72),
		Vector2(barrel_len - 4.0, -barrel_h),
		Vector2(barrel_len + 2.0, -barrel_h * 1.15),
		Vector2(barrel_len + 2.0, barrel_h * 1.15),
		Vector2(barrel_len - 4.0, barrel_h),
		Vector2(-6.0, barrel_h * 0.72),
	])
	_add_outlined_poly(_snout_node, barrel_pts, head_col, outline_col, 3.2)
	var rim_col: Color = Color(1.0, 0.88, 0.26) if with_sun_petals else (Color(1.0, 0.72, 0.24) if is_tier2_super else shade_col)
	_add_outlined_ellipse(_snout_node, Vector2(barrel_len + 1.0, 0.0), 8.5 if is_tier2_super else 6.8, barrel_h * 1.08, rim_col, outline_col, 2.8)
	var hole_col: Color = Color(1.0, 0.42, 0.14) if is_tier2_super else Color(0.08, 0.18, 0.06)
	_add_ellipse_child(_snout_node, Vector2(barrel_len + 2.0, 0.0), 4.6 if is_tier2_super else 3.8, barrel_h * 0.68, hole_col)

	# Expressive PvZ2 eyes + fierce or cheerful brows.
	_add_eye(eyes_node, Vector2(7.0, -76.0), 8.2, 9.4, Vector2(2.4, -0.8), outline_col)
	_add_eye(eyes_node, Vector2(-6.0, -75.0), 6.2, 7.6, Vector2(2.0, -0.6), outline_col)
	if with_cherry_stems or is_tier2_super:
		_add_brow(eyes_node, Vector2(-12.0, -86.0), Vector2(16.0, -82.0), outline_col, 3.8)
	elif with_sun_petals:
		_add_ellipse_child(eyes_node, Vector2(4.0, -63.0), 5.5, 3.2, Color(1.0, 0.56, 0.36, 0.65))


func _build_sunflower_plant() -> void:
	_add_leaf(base_leaves, Vector2(-24.0, -4.0), Vector2(26.0, 11.0), -0.26, Color(0.24, 0.66, 0.15), OUTLINE_GREEN)
	_add_leaf(base_leaves, Vector2(24.0, -4.0), Vector2(26.0, 11.0), 0.26, Color(0.32, 0.76, 0.18), OUTLINE_GREEN)
	var stem_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-6.0, -2.0), Vector2(-5.0, -44.0), Vector2(5.0, -44.0), Vector2(6.0, -2.0),
	])
	_add_outlined_poly(stem_node, stem_pts, Color(0.32, 0.76, 0.18), OUTLINE_GREEN, 2.8)
	_add_leaf(stem_node, Vector2(16.0, -24.0), Vector2(14.0, 6.5), 0.45, Color(0.38, 0.84, 0.22), OUTLINE_GREEN)

	var center: Vector2 = Vector2(0.0, -68.0)
	_halo_petals = Node2D.new()
	_halo_petals.position = center
	head_pivot.add_child(_halo_petals)
	_add_sun_petal_ring(_halo_petals, Vector2.ZERO, 37.0, 14, Color(1.0, 0.72, 0.08), Color(1.0, 0.90, 0.20), OUTLINE_WARM)

	_add_outlined_ellipse(head_pivot, center, 25.0, 24.0, Color(0.56, 0.34, 0.14), OUTLINE_WARM, 3.2)
	_add_ellipse_child(head_pivot, center + Vector2(-4.0, -5.0), 17.0, 15.0, Color(0.68, 0.44, 0.19, 0.72))

	_add_eye(eyes_node, Vector2(-9.0, -72.0), 6.2, 7.6, Vector2(1.0, -0.5), OUTLINE_WARM)
	_add_eye(eyes_node, Vector2(9.0, -72.0), 6.2, 7.6, Vector2(1.0, -0.5), OUTLINE_WARM)
	_add_ellipse_child(eyes_node, Vector2(-15.0, -63.0), 5.0, 3.0, Color(1.0, 0.56, 0.40, 0.75))
	_add_ellipse_child(eyes_node, Vector2(15.0, -63.0), 5.0, 3.0, Color(1.0, 0.56, 0.40, 0.75))
	_add_smile(eyes_node, Vector2(0.0, -61.0), 11.0, 6.0, OUTLINE_WARM, 3.0)


func _build_nut_plant(
	body_col: Color,
	highlight_col: Color,
	outline_col: Color,
	with_pea_cannon: bool,
	with_cherry_crest: bool,
	with_sun_petals: bool,
	with_potato_antenna: bool
) -> void:
	if with_pea_cannon:
		muzzle_marker.position = Vector2(50.0, -18.0)

	if with_potato_antenna:
		# Low dirt collar for Potato-Nut.
		_add_outlined_ellipse(base_leaves, Vector2(0.0, -4.0), 42.0, 14.0, Color(0.42, 0.28, 0.15), OUTLINE_WARM, 2.8)
	elif with_pea_cannon:
		_add_leaf(base_leaves, Vector2(-26.0, -2.0), Vector2(22.0, 9.0), -0.25, Color(0.28, 0.74, 0.16), OUTLINE_GREEN)
		_add_leaf(base_leaves, Vector2(26.0, -2.0), Vector2(22.0, 9.0), 0.25, Color(0.32, 0.80, 0.20), OUTLINE_GREEN)

	var nut_center: Vector2 = Vector2(0.0, -42.0 if not with_potato_antenna else -36.0)
	if with_sun_petals:
		_halo_petals = Node2D.new()
		_halo_petals.position = nut_center
		head_pivot.add_child(_halo_petals)
		_add_sun_petal_ring(_halo_petals, Vector2.ZERO, 43.0, 14, Color(1.0, 0.74, 0.10), Color(1.0, 0.92, 0.24), OUTLINE_WARM)

	# Chunky asymmetric Wall-nut silhouette.
	var nut_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-32.0, -10.0), Vector2(-36.0, -34.0), Vector2(-30.0, -62.0),
		Vector2(-16.0, -82.0), Vector2(4.0, -85.0), Vector2(22.0, -76.0),
		Vector2(34.0, -52.0), Vector2(36.0, -24.0), Vector2(26.0, -4.0),
		Vector2(0.0, 2.0), Vector2(-24.0, -1.0),
	])
	if with_potato_antenna:
		for i: int in range(nut_pts.size()):
			nut_pts[i] = Vector2(nut_pts[i].x * 1.06, nut_pts[i].y * 0.84)

	_add_outlined_poly(head_pivot, nut_pts, body_col, outline_col, 3.6)
	_add_ellipse_child(head_pivot, nut_center + Vector2(-9.0, -14.0), 14.0, 18.0, Color(highlight_col.r, highlight_col.g, highlight_col.b, 0.56))
	_add_ellipse_child(head_pivot, nut_center + Vector2(14.0, 10.0), 10.0, 14.0, Color(outline_col.r, outline_col.g, outline_col.b, 0.18))

	if with_cherry_crest:
		var stem_pts: PackedVector2Array = PackedVector2Array([
			Vector2(-2.0, -82.0), Vector2(4.0, -104.0), Vector2(14.0, -108.0), Vector2(10.0, -84.0),
		])
		_add_outlined_poly(details_node, stem_pts, Color(0.28, 0.76, 0.18), OUTLINE_GREEN, 2.6)
		_add_leaf(details_node, Vector2(20.0, -102.0), Vector2(16.0, 7.0), 0.30, Color(0.38, 0.86, 0.22), OUTLINE_GREEN)
	elif with_pea_cannon:
		_add_leaf(details_node, Vector2(-14.0, -84.0), Vector2(16.0, 7.5), -0.45, Color(0.34, 0.82, 0.20), OUTLINE_GREEN)
		_snout_node = Node2D.new()
		_snout_node.position = Vector2(26.0, -44.0)
		head_pivot.add_child(_snout_node)
		var barrel_pts: PackedVector2Array = PackedVector2Array([
			Vector2(-6.0, -11.0), Vector2(20.0, -15.0), Vector2(25.0, -16.0),
			Vector2(25.0, 16.0), Vector2(20.0, 15.0), Vector2(-6.0, 11.0),
		])
		_add_outlined_poly(_snout_node, barrel_pts, Color(0.42, 0.84, 0.22), OUTLINE_GREEN, 3.0)
		_add_outlined_ellipse(_snout_node, Vector2(24.0, 0.0), 7.0, 15.5, Color(0.28, 0.68, 0.14), OUTLINE_GREEN, 2.6)
		_add_ellipse_child(_snout_node, Vector2(25.0, 0.0), 4.0, 9.5, Color(0.08, 0.18, 0.06))
	elif with_potato_antenna:
		var ant_stem: PackedVector2Array = PackedVector2Array([
			Vector2(-2.5, -68.0), Vector2(-2.0, -90.0), Vector2(2.5, -90.0), Vector2(2.5, -68.0),
		])
		_add_outlined_poly(details_node, ant_stem, Color(0.55, 0.56, 0.50), OUTLINE_WARM, 2.0)
		_antenna_bulb = _add_outlined_ellipse(details_node, Vector2(0.0, -94.0), 9.0, 9.0, Color(1.0, 0.22, 0.16), OUTLINE_CRIMSON, 2.4)

	# Three expression layers for damage stages 0, 1, 2.
	var eye_y: float = -48.0 if not with_potato_antenna else -40.0
	_eyes_healthy = Node2D.new()
	eyes_node.add_child(_eyes_healthy)
	_add_eye(_eyes_healthy, Vector2(-12.0, eye_y), 8.0, 9.2, Vector2(2.0, -0.5), outline_col)
	_add_eye(_eyes_healthy, Vector2(11.0, eye_y - 1.0), 8.4, 9.6, Vector2(2.0, -0.5), outline_col)
	if with_cherry_crest or with_pea_cannon:
		_add_brow(_eyes_healthy, Vector2(-22.0, eye_y - 12.0), Vector2(-4.0, eye_y - 8.0), outline_col, 3.6)
		_add_brow(_eyes_healthy, Vector2(3.0, eye_y - 8.0), Vector2(22.0, eye_y - 13.0), outline_col, 3.6)
	_add_smile(_eyes_healthy, Vector2(0.0, eye_y + 16.0), 10.0, 4.5, outline_col, 2.8)

	_eyes_stage_1 = Node2D.new()
	_eyes_stage_1.visible = false
	eyes_node.add_child(_eyes_stage_1)
	_add_eye(_eyes_stage_1, Vector2(-12.0, eye_y), 8.2, 8.8, Vector2(1.4, 1.0), outline_col)
	_add_eye(_eyes_stage_1, Vector2(11.0, eye_y - 1.0), 8.2, 8.8, Vector2(1.4, 1.0), outline_col)
	_add_brow(_eyes_stage_1, Vector2(-22.0, eye_y - 8.0), Vector2(-5.0, eye_y - 13.0), outline_col, 3.2)
	_add_brow(_eyes_stage_1, Vector2(4.0, eye_y - 13.0), Vector2(22.0, eye_y - 8.0), outline_col, 3.2)
	_add_frown(_eyes_stage_1, Vector2(0.0, eye_y + 18.0), 9.0, 4.0, outline_col, 2.8)

	_eyes_stage_2 = Node2D.new()
	_eyes_stage_2.visible = false
	eyes_node.add_child(_eyes_stage_2)
	_add_eye(_eyes_stage_2, Vector2(-12.0, eye_y + 2.0), 7.8, 7.6, Vector2(0.8, 1.8), outline_col)
	_add_eye(_eyes_stage_2, Vector2(11.0, eye_y + 2.0), 7.8, 7.6, Vector2(0.8, 1.8), outline_col)
	_add_ellipse_child(_eyes_stage_2, Vector2(-17.0, eye_y + 11.0), 3.4, 5.2, Color(0.45, 0.85, 1.0, 0.90))
	_add_frown(_eyes_stage_2, Vector2(0.0, eye_y + 20.0), 11.0, 6.0, outline_col, 3.0)

	# Damage cracks overlays.
	_crack_stage_1 = Node2D.new()
	_crack_stage_1.visible = false
	overlay_node.add_child(_crack_stage_1)
	_add_crack_line(_crack_stage_1, PackedVector2Array([
		Vector2(-24.0, -68.0), Vector2(-15.0, -56.0), Vector2(-19.0, -45.0), Vector2(-10.0, -35.0),
	]), outline_col, 3.2)
	_add_crack_line(_crack_stage_1, PackedVector2Array([
		Vector2(20.0, -64.0), Vector2(14.0, -52.0), Vector2(22.0, -40.0),
	]), outline_col, 2.8)

	_crack_stage_2 = Node2D.new()
	_crack_stage_2.visible = false
	overlay_node.add_child(_crack_stage_2)
	_add_crack_line(_crack_stage_2, PackedVector2Array([
		Vector2(-6.0, -82.0), Vector2(-2.0, -65.0), Vector2(-12.0, -52.0), Vector2(-4.0, -24.0), Vector2(-12.0, -8.0),
	]), outline_col, 4.0)
	_add_crack_line(_crack_stage_2, PackedVector2Array([
		Vector2(28.0, -42.0), Vector2(16.0, -30.0), Vector2(24.0, -14.0),
	]), outline_col, 3.5)
	var chip_pts: PackedVector2Array = PackedVector2Array([
		Vector2(4.0, -85.0), Vector2(16.0, -78.0), Vector2(8.0, -70.0), Vector2(-2.0, -76.0),
	])
	_add_poly(_crack_stage_2, chip_pts, Color(outline_col.r, outline_col.g, outline_col.b, 0.85))


func _build_mine_plant(
	spud_col: Color,
	bulb_col: Color,
	with_pea_snout: bool,
	with_sun_petals: bool,
	with_cherry_style: bool
) -> void:
	if with_pea_snout:
		muzzle_marker.position = Vector2(44.0, -6.0)

	# Buried dirt mound group (shown while arming).
	_buried_group = Node2D.new()
	_buried_group.name = "BuriedState"
	_buried_group.visible = false
	head_pivot.add_child(_buried_group)

	_add_outlined_ellipse(_buried_group, Vector2(0.0, -8.0), 40.0, 18.0, Color(0.44, 0.29, 0.16), OUTLINE_WARM, 3.0)
	_add_outlined_ellipse(_buried_group, Vector2(-18.0, -4.0), 14.0, 9.0, Color(0.52, 0.35, 0.20), OUTLINE_WARM, 2.2)
	_add_outlined_ellipse(_buried_group, Vector2(18.0, -3.0), 15.0, 9.0, Color(0.38, 0.24, 0.13), OUTLINE_WARM, 2.2)
	_add_outlined_ellipse(_buried_group, Vector2(0.0, -24.0), 6.0, 6.0, Color(0.64, 0.22, 0.18), OUTLINE_WARM, 2.0)
	_add_eye(_buried_group, Vector2(-8.0, -14.0), 4.8, 5.2, Vector2(1.0, 0.0), OUTLINE_WARM)
	_add_eye(_buried_group, Vector2(8.0, -14.0), 4.8, 5.2, Vector2(1.0, 0.0), OUTLINE_WARM)

	# Armed popped-up spud group.
	_armed_group = Node2D.new()
	_armed_group.name = "ArmedState"
	head_pivot.add_child(_armed_group)

	if with_sun_petals:
		_halo_petals = Node2D.new()
		_halo_petals.position = Vector2(0.0, -26.0)
		_armed_group.add_child(_halo_petals)
		_add_sun_petal_ring(_halo_petals, Vector2.ZERO, 40.0, 12, Color(1.0, 0.74, 0.10), Color(1.0, 0.92, 0.24), OUTLINE_WARM)

	# Dirt collar base.
	_add_outlined_ellipse(_armed_group, Vector2(0.0, -4.0), 42.0, 14.0, Color(0.42, 0.27, 0.14), OUTLINE_WARM, 2.8)
	# Plump spud dome.
	var outline_col: Color = OUTLINE_CRIMSON if with_cherry_style else (OUTLINE_GREEN if with_pea_snout else OUTLINE_WARM)
	_add_outlined_ellipse(_armed_group, Vector2(0.0, -26.0), 34.0, 26.0, spud_col, outline_col, 3.4)
	_add_ellipse_child(_armed_group, Vector2(-10.0, -35.0), 12.0, 8.0, Color(1.0, 0.95, 0.80, 0.48))

	# Antenna + blinking beacon.
	var ant: PackedVector2Array = PackedVector2Array([
		Vector2(-2.5, -50.0), Vector2(-2.0, -72.0), Vector2(2.5, -72.0), Vector2(2.5, -50.0),
	])
	_add_outlined_poly(_armed_group, ant, Color(0.54, 0.56, 0.52), outline_col, 2.2)
	_antenna_bulb = _add_outlined_ellipse(_armed_group, Vector2(0.0, -76.0), 9.5, 9.5, bulb_col, OUTLINE_CRIMSON, 2.6)

	if with_cherry_style:
		_add_leaf(_armed_group, Vector2(15.0, -68.0), Vector2(15.0, 6.5), 0.35, Color(0.34, 0.82, 0.20), OUTLINE_GREEN)
	if with_pea_snout:
		_snout_node = Node2D.new()
		_snout_node.position = Vector2(26.0, -26.0)
		_armed_group.add_child(_snout_node)
		var barrel_pts: PackedVector2Array = PackedVector2Array([
			Vector2(-6.0, -10.0), Vector2(18.0, -13.0), Vector2(22.0, -14.0),
			Vector2(22.0, 14.0), Vector2(18.0, 13.0), Vector2(-6.0, 10.0),
		])
		_add_outlined_poly(_snout_node, barrel_pts, Color(0.45, 0.88, 0.22), OUTLINE_GREEN, 2.8)
		_add_outlined_ellipse(_snout_node, Vector2(21.0, 0.0), 6.0, 13.5, Color(0.28, 0.70, 0.14), OUTLINE_GREEN, 2.4)
		_add_ellipse_child(_snout_node, Vector2(22.0, 0.0), 3.4, 8.0, Color(0.08, 0.18, 0.06))

	_add_eye(_armed_group, Vector2(-11.0, -29.0), 7.2, 8.0, Vector2(1.8, -0.4), outline_col)
	_add_eye(_armed_group, Vector2(10.0, -29.0), 7.2, 8.0, Vector2(1.8, -0.4), outline_col)
	if with_cherry_style:
		_add_brow(_armed_group, Vector2(-20.0, -39.0), Vector2(-4.0, -34.0), outline_col, 3.4)
		_add_brow(_armed_group, Vector2(3.0, -34.0), Vector2(19.0, -39.0), outline_col, 3.4)
	_add_smile(_armed_group, Vector2(0.0, -16.0), 10.0, 4.5, outline_col, 2.6)
	# Buck tooth for classic Potato Mine charm!
	if not with_cherry_style:
		_add_outlined_poly(_armed_group, PackedVector2Array([
			Vector2(-3.5, -14.0), Vector2(3.5, -14.0), Vector2(3.0, -8.0), Vector2(-3.0, -8.0),
		]), Color.WHITE, outline_col, 1.8)


func _build_cherry_bomb_plant(is_sun_bomb: bool) -> void:
	if is_sun_bomb:
		_halo_petals = Node2D.new()
		_halo_petals.position = Vector2(0.0, -40.0)
		head_pivot.add_child(_halo_petals)
		_add_sun_petal_ring(_halo_petals, Vector2.ZERO, 50.0, 16, Color(1.0, 0.68, 0.08), Color(1.0, 0.94, 0.28), OUTLINE_WARM)

	# Twin curved bright-green stems joining at top apex.
	var stem_l: PackedVector2Array = PackedVector2Array([
		Vector2(-22.0, -46.0), Vector2(-14.0, -76.0), Vector2(-2.0, -96.0),
		Vector2(4.0, -92.0), Vector2(-6.0, -72.0), Vector2(-14.0, -44.0),
	])
	var stem_r: PackedVector2Array = PackedVector2Array([
		Vector2(20.0, -42.0), Vector2(14.0, -72.0), Vector2(2.0, -94.0),
		Vector2(-4.0, -90.0), Vector2(8.0, -68.0), Vector2(12.0, -40.0),
	])
	_add_outlined_poly(stem_node, stem_l, Color(0.30, 0.78, 0.18), OUTLINE_GREEN, 2.6)
	_add_outlined_poly(stem_node, stem_r, Color(0.36, 0.84, 0.22), OUTLINE_GREEN, 2.6)
	_add_leaf(details_node, Vector2(16.0, -92.0), Vector2(18.0, 8.0), 0.28, Color(0.40, 0.88, 0.24), OUTLINE_GREEN)

	var body_a: Color = Color(1.0, 0.56, 0.12) if is_sun_bomb else Color(0.88, 0.12, 0.22)
	var body_b: Color = Color(1.0, 0.72, 0.16) if is_sun_bomb else Color(0.95, 0.18, 0.28)
	var hl_col: Color = Color(1.0, 0.98, 0.76, 0.82) if is_sun_bomb else Color(1.0, 0.68, 0.72, 0.72)
	var outline_col: Color = OUTLINE_WARM if is_sun_bomb else OUTLINE_CRIMSON

	# Left cherry (larger).
	_add_outlined_ellipse(head_pivot, Vector2(-19.0, -28.0), 25.0, 24.0, body_a, outline_col, 3.4)
	_add_ellipse_child(details_node, Vector2(-27.0, -38.0), 8.5, 5.5, hl_col)
	_add_eye(eyes_node, Vector2(-26.0, -32.0), 5.8, 6.4, Vector2(1.4, -0.4), outline_col)
	_add_eye(eyes_node, Vector2(-12.0, -31.0), 5.8, 6.4, Vector2(1.4, -0.4), outline_col)
	_add_brow(eyes_node, Vector2(-33.0, -41.0), Vector2(-18.0, -36.0), outline_col, 3.4)
	_add_brow(eyes_node, Vector2(-18.0, -36.0), Vector2(-5.0, -41.0), outline_col, 3.4)
	_add_smile(eyes_node, Vector2(-19.0, -19.0), 10.0, 5.5, outline_col, 2.8)

	# Right cherry (slightly tilted & mischievous).
	_add_outlined_ellipse(head_pivot, Vector2(21.0, -24.0), 22.0, 21.0, body_b, outline_col, 3.4)
	_add_ellipse_child(details_node, Vector2(14.0, -33.0), 7.5, 4.8, hl_col)
	_add_eye(eyes_node, Vector2(15.0, -27.0), 5.4, 6.0, Vector2(1.2, -0.4), outline_col)
	_add_eye(eyes_node, Vector2(28.0, -26.0), 5.4, 6.0, Vector2(1.2, -0.4), outline_col)
	_add_brow(eyes_node, Vector2(9.0, -35.0), Vector2(22.0, -31.0), outline_col, 3.2)
	_add_brow(eyes_node, Vector2(22.0, -31.0), Vector2(34.0, -35.0), outline_col, 3.2)
	_add_smile(eyes_node, Vector2(21.0, -16.0), 9.0, 5.0, outline_col, 2.6)


func _build_fallback_plant(plant_data: PlantData) -> void:
	var primary: Color = Color(0.40, 0.85, 0.30)
	if plant_data != null:
		if plant_data.has_tag("cherry") or plant_data.has_tag("explosive"):
			primary = Color(0.92, 0.22, 0.30)
		elif plant_data.has_tag("producer"):
			primary = Color(1.0, 0.78, 0.16)
		elif plant_data.has_tag("defensive"):
			primary = Color(0.76, 0.54, 0.28)
	_build_shooter_plant(primary, primary.darkened(0.28), primary.lightened(0.35), OUTLINE_GREEN, _is_hybrid, false, _tier >= 2)


# ------------------------------------------------------------------------------
# Procedural Polygon2D Vector Art Primitives
# ------------------------------------------------------------------------------

func _add_outlined_ellipse(
	parent: Node2D,
	center: Vector2,
	rx: float,
	ry: float,
	fill_col: Color,
	outline_col: Color,
	outline_width: float,
	segments: int = 22
) -> Polygon2D:
	if outline_width > 0.0 and outline_col.a > 0.01:
		var border: Polygon2D = _make_ellipse_poly(center, rx + outline_width, ry + outline_width, outline_col, segments)
		parent.add_child(border)
	var fill: Polygon2D = _make_ellipse_poly(center, rx, ry, fill_col, segments)
	parent.add_child(fill)
	return fill


func _add_ellipse_child(parent: Node2D, center: Vector2, rx: float, ry: float, col: Color, segments: int = 18) -> Polygon2D:
	var poly: Polygon2D = _make_ellipse_poly(center, rx, ry, col, segments)
	parent.add_child(poly)
	return poly


func _make_ellipse_poly(center: Vector2, rx: float, ry: float, col: Color, segments: int = 20) -> Polygon2D:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segments)
	for i: int in range(segments):
		var angle: float = TAU * float(i) / float(segments)
		pts[i] = center + Vector2(cos(angle) * rx, sin(angle) * ry)
	var poly: Polygon2D = Polygon2D.new()
	poly.polygon = pts
	poly.color = col
	return poly


func _add_outlined_poly(parent: Node2D, pts: PackedVector2Array, fill_col: Color, outline_col: Color, outline_width: float) -> Polygon2D:
	var fill: Polygon2D = Polygon2D.new()
	fill.polygon = pts
	fill.color = fill_col
	parent.add_child(fill)
	if outline_width > 0.0 and outline_col.a > 0.01:
		var line: Line2D = Line2D.new()
		line.points = pts
		line.closed = true
		line.width = outline_width
		line.default_color = outline_col
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.antialiased = true
		parent.add_child(line)
	return fill


func _add_poly(parent: Node2D, pts: PackedVector2Array, col: Color) -> Polygon2D:
	var poly: Polygon2D = Polygon2D.new()
	poly.polygon = pts
	poly.color = col
	parent.add_child(poly)
	return poly


func _add_leaf(parent: Node2D, center: Vector2, half_size: Vector2, rot: float, fill_col: Color, outline_col: Color) -> void:
	var local_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-half_size.x, 0.0),
		Vector2(-half_size.x * 0.35, -half_size.y),
		Vector2(half_size.x * 0.45, -half_size.y * 0.72),
		Vector2(half_size.x, 0.0),
		Vector2(half_size.x * 0.45, half_size.y * 0.72),
		Vector2(-half_size.x * 0.35, half_size.y),
	])
	var xform: Transform2D = Transform2D(rot, center)
	var world_pts: PackedVector2Array = PackedVector2Array()
	world_pts.resize(local_pts.size())
	for i: int in range(local_pts.size()):
		world_pts[i] = xform * local_pts[i]
	_add_outlined_poly(parent, world_pts, fill_col, outline_col, 2.4)


func _add_sun_petal_ring(
	parent: Node2D,
	center: Vector2,
	radius: float,
	count: int,
	outer_col: Color,
	inner_col: Color,
	outline_col: Color
) -> void:
	for i: int in range(count):
		var ang: float = TAU * float(i) / float(count)
		var dir: Vector2 = Vector2(cos(ang), sin(ang))
		var p_col: Color = outer_col if (i % 2 == 0) else inner_col
		_add_leaf(parent, center + dir * (radius * 0.72), Vector2(radius * 0.44, radius * 0.19), ang, p_col, outline_col)


func _add_eye(parent: Node2D, center: Vector2, rx: float, ry: float, pupil_offset: Vector2, outline_col: Color) -> void:
	_add_outlined_ellipse(parent, center, rx, ry, Color.WHITE, outline_col, 2.0, 16)
	_add_ellipse_child(parent, center + pupil_offset, rx * 0.48, ry * 0.50, Color(0.08, 0.08, 0.10), 12)
	_add_ellipse_child(parent, center + pupil_offset + Vector2(-rx * 0.18, -ry * 0.22), rx * 0.20, ry * 0.20, Color.WHITE, 10)


func _add_brow(parent: Node2D, p0: Vector2, p1: Vector2, col: Color, width: float) -> void:
	var line: Line2D = Line2D.new()
	line.points = PackedVector2Array([p0, p1])
	line.width = width
	line.default_color = col
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.antialiased = true
	parent.add_child(line)


func _add_smile(parent: Node2D, center: Vector2, half_w: float, depth: float, col: Color, width: float) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		center + Vector2(-half_w, -depth * 0.35),
		center + Vector2(-half_w * 0.45, depth * 0.55),
		center + Vector2(0.0, depth * 0.85),
		center + Vector2(half_w * 0.45, depth * 0.55),
		center + Vector2(half_w, -depth * 0.35),
	])
	var line: Line2D = Line2D.new()
	line.points = pts
	line.width = width
	line.default_color = col
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.antialiased = true
	parent.add_child(line)


func _add_frown(parent: Node2D, center: Vector2, half_w: float, depth: float, col: Color, width: float) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		center + Vector2(-half_w, depth * 0.55),
		center + Vector2(-half_w * 0.45, -depth * 0.35),
		center + Vector2(0.0, -depth * 0.65),
		center + Vector2(half_w * 0.45, -depth * 0.35),
		center + Vector2(half_w, depth * 0.55),
	])
	var line: Line2D = Line2D.new()
	line.points = pts
	line.width = width
	line.default_color = col
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.antialiased = true
	parent.add_child(line)


func _load_optional_texture(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	var loaded: Resource = ResourceLoader.load(path)
	if loaded is Texture2D:
		var tex: Texture2D = loaded as Texture2D
		if tex.get_width() > 0 and tex.get_height() > 0:
			return tex
	return null


func _build_iron_armor_overlay() -> Node2D:
	var armor: Node2D = Node2D.new()
	armor.name = "IronArmorOverlay"
	var helm_tex: Texture2D = _load_optional_texture(IRON_ARMOR_TEX_PATH)
	if helm_tex != null:
		var helm_sp: Sprite2D = Sprite2D.new()
		helm_sp.name = "IronHelmetSprite"
		helm_sp.texture = helm_tex
		var target_w: float = 104.0 if _using_painted_sprite else 86.0
		var sc: float = target_w / float(maxi(helm_tex.get_width(), helm_tex.get_height()))
		helm_sp.scale = Vector2(sc, sc)
		helm_sp.position = Vector2(0.0, -90.0 if _using_painted_sprite else -76.0)
		armor.add_child(helm_sp)
		return armor

	var steel_dark: Color = Color(0.16, 0.20, 0.25, 1.0)
	var steel_mid: Color = Color(0.70, 0.78, 0.86, 1.0)
	var steel_hi: Color = Color(0.94, 0.98, 1.0, 0.90)
	var sy: float = 1.24 if _using_painted_sprite else 1.0
	var sx: float = 1.12 if _using_painted_sprite else 1.0
	# Riveted iron helmet dome over top of Wall-nut / defensive hybrid.
	var helm_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-38.0 * sx, -58.0 * sy), Vector2(-34.0 * sx, -82.0 * sy), Vector2(-14.0 * sx, -96.0 * sy),
		Vector2(14.0 * sx, -96.0 * sy), Vector2(34.0 * sx, -82.0 * sy), Vector2(38.0 * sx, -58.0 * sy),
		Vector2(26.0 * sx, -64.0 * sy), Vector2(0.0, -66.0 * sy), Vector2(-26.0 * sx, -64.0 * sy),
	])
	_add_outlined_poly(armor, helm_pts, steel_mid, steel_dark, 3.2)
	_add_poly(armor, PackedVector2Array([
		Vector2(-24.0 * sx, -82.0 * sy), Vector2(-6.0 * sx, -90.0 * sy), Vector2(4.0 * sx, -88.0 * sy), Vector2(-14.0 * sx, -70.0 * sy),
	]), steel_hi)
	# Bottom iron jaw-guard plate.
	var guard_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-36.0 * sx, -20.0 * sy), Vector2(-24.0 * sx, -26.0 * sy), Vector2(24.0 * sx, -26.0 * sy),
		Vector2(36.0 * sx, -20.0 * sy), Vector2(28.0 * sx, -2.0), Vector2(0.0, 4.0), Vector2(-28.0 * sx, -2.0),
	])
	_add_outlined_poly(armor, guard_pts, steel_mid.darkened(0.12), steel_dark, 3.0)
	# Glowing emerald Plant Food crest gem & metallic rivets.
	_add_outlined_ellipse(armor, Vector2(0.0, -80.0 * sy), 7.5, 7.5, Color(0.28, 1.0, 0.44), steel_dark, 2.0, 12)
	_add_ellipse_child(armor, Vector2(-24.0 * sx, -69.0 * sy), 3.2, 3.2, steel_dark, 8)
	_add_ellipse_child(armor, Vector2(24.0 * sx, -69.0 * sy), 3.2, 3.2, steel_dark, 8)
	_add_ellipse_child(armor, Vector2(-20.0 * sx, -12.0 * sy), 3.2, 3.2, steel_dark, 8)
	_add_ellipse_child(armor, Vector2(20.0 * sx, -12.0 * sy), 3.2, 3.2, steel_dark, 8)
	return armor


func _add_crack_line(parent: Node2D, pts: PackedVector2Array, col: Color, width: float) -> void:
	var line: Line2D = Line2D.new()
	line.points = pts
	line.width = width
	line.default_color = col
	line.joint_mode = Line2D.LINE_JOINT_SHARP
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	parent.add_child(line)
