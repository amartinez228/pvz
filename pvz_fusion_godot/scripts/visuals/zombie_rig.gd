class_name ZombieRig
extends Node2D

## Modular PvZ2-styled cutout Node2D zombie rig (facing left) supporting all
## Adventure 1-5 normal, armored, athletic, and PvZ Fusion hybrid zombies.

const HIT_FLASH_SHADER: Shader = preload("res://assets/shaders/hit_flash.gdshader")
const FUSION_AURA_SHADER: Shader = preload("res://assets/shaders/fusion_aura.gdshader")
const HIT_FLASH_DURATION: float = 0.20
const NORMAL_ZOMBIE_TEX_PATH: String = "res://assets/art/zombies/normal_zombie.png"
const ZOMBIE_HEAD_TEX_PATH: String = "res://assets/art/ui/zombie_head.png"
const SOFT_SHADOW_TEX_PATH: String = "res://assets/art/props/soft_shadow.png"
const CONE_DAMAGED_TEX_PATH: String = "res://assets/art/props/cone_damaged.png"
const BUCKET_DAMAGED_TEX_PATH: String = "res://assets/art/props/bucket_damaged.png"
const ZOMBIE_ARM_TEX_PATH: String = "res://assets/art/props/zombie_arm.png"
const DIRT_CRUMBS_TEX_PATH: String = "res://assets/art/vfx/vfx_dirt_crumbs.png"
const PARTS_DIR: String = "res://assets/art/parts/zombies/"
const DEBRIS_GRAVITY: float = 980.0
const DEBRIS_GROUND_Y: float = 42.0

const OUTLINE_DARK: Color = Color(0.11, 0.13, 0.14, 1.0)
const SKIN_ZOMBIE: Color = Color(0.58, 0.70, 0.53, 1.0)
const SKIN_SHADE: Color = Color(0.44, 0.55, 0.40, 1.0)
const COAT_BROWN: Color = Color(0.36, 0.27, 0.22, 1.0)
const COAT_LIGHT: Color = Color(0.47, 0.36, 0.29, 1.0)
const PANTS_SLATE: Color = Color(0.24, 0.28, 0.35, 1.0)

var rig_root: Node2D = null
var shadow_node: Node2D = null
var plant_food_aura: ColorRect = null
var body_pivot: Node2D = null
var legs_pivot: Node2D = null
var back_leg: Node2D = null
var front_leg: Node2D = null
var torso_pivot: Node2D = null
var back_arm: Node2D = null
var front_arm: Node2D = null
var head_pivot: Node2D = null
var armor_pivot: Node2D = null
var prop_pivot: Node2D = null
var muzzle_marker: Marker2D = null
var vfx_anchor: Marker2D = null

var _zombie_id: String = "normal_zombie"
var _armor_type: String = "none"
var _hit_material: ShaderMaterial = null
var _pf_aura_material: ShaderMaterial = null
var _has_plant_food_glow: bool = false
var _flash_timer: float = 0.0
var _anim_time: float = 0.0
var _anim_phase: float = 0.0
var _is_walking: bool = true
var _walk_speed_scale: float = 1.0
var _is_eating: bool = false
var _is_vaulting: bool = false
var _is_dead: bool = false
var _armor_stage: int = 0
var _armor_broken: bool = false
var _limb_stage: int = 0

var _armor_dent_1: Node2D = null
var _armor_dent_2: Node2D = null
var _flag_cloth: Polygon2D = null
var _pea_snout: Node2D = null
var _main_sprite: Sprite2D = null
var _using_painted_sprite: bool = false
var _using_articulated_puppet: bool = false
var _using_blender_atlas: bool = false
var _blender_atlas: BlenderCharacterAtlas = null
var _blender_sprite: AnimatedSprite2D = null
var _blender_display_scale: float = 1.0
var _blender_default_action: StringName = &"Walk"
var _prop_lost: bool = false
var _pending_atlas_swap_id: String = ""
var _jaw_pivot: Node2D = null
var _head_sprite: Sprite2D = null
var _armor_sprite: Sprite2D = null
var _flag_sprite: Sprite2D = null
var _armor_base_pos: Vector2 = Vector2.ZERO
var _armor_base_rot: float = 0.0
var _hit_recoil_impulse: float = 0.0
var _hat_rattle_timer: float = 0.0
var _chomp_crumb_sprite: Sprite2D = null
var _chomp_crumb_timer: float = 0.0
var _chomp_crumb_origin: Vector2 = Vector2.ZERO
var _ash_eyes_node: Node2D = null
var _pf_sparkle_overlay: _PlantFoodSparkleOverlay = null
var _active_tween: Tween = null
var _action_tween: Tween = null
var _debris_entries: Array[Dictionary] = []


class _PlantFoodSparkleOverlay extends Node2D:
	var elapsed: float = 0.0

	func _draw() -> void:
		for i: int in range(6):
			var phase: float = fmod(elapsed * 0.95 + float(i) * 0.167, 1.0)
			var sx: float = sin(float(i) * 2.1 + elapsed * 2.4) * 34.0
			var sy: float = lerpf(32.0, -96.0, phase)
			var alpha: float = sin(phase * PI) * 0.92
			var rad: float = lerpf(4.8, 2.2, phase)
			draw_circle(Vector2(sx, sy), rad * 1.6, Color(0.20, 1.0, 0.40, alpha * 0.45))
			draw_circle(Vector2(sx, sy), rad, Color(0.86, 1.0, 0.72, alpha))


func _init() -> void:
	_anim_phase = fmod(float(get_instance_id() % 991) * 0.41, TAU)
	_ensure_skeleton_nodes()


func _ready() -> void:
	_ensure_skeleton_nodes()


func setup(zombie_data: ZombieData) -> void:
	_ensure_skeleton_nodes()
	_kill_all_tweens()
	_clear_debris_nodes()
	_clear_visual_layers()

	_flash_timer = 0.0
	_is_walking = true
	_walk_speed_scale = 1.0
	_is_eating = false
	_is_vaulting = false
	_is_dead = false
	_armor_stage = 0
	_armor_broken = false
	_limb_stage = 0
	_has_plant_food_glow = false
	_armor_dent_1 = null
	_armor_dent_2 = null
	_flag_cloth = null
	_pea_snout = null
	_main_sprite = null
	_using_painted_sprite = false
	_using_articulated_puppet = false
	_using_blender_atlas = false
	_blender_atlas = null
	_blender_sprite = null
	_blender_display_scale = 1.0
	_blender_default_action = &"Walk"
	_prop_lost = false
	_pending_atlas_swap_id = ""
	_jaw_pivot = null
	_head_sprite = null
	_armor_sprite = null
	_flag_sprite = null
	_armor_base_pos = Vector2.ZERO
	_armor_base_rot = 0.0
	_hit_recoil_impulse = 0.0
	_hat_rattle_timer = 0.0
	_chomp_crumb_timer = 0.0
	if _chomp_crumb_sprite != null:
		_chomp_crumb_sprite.visible = false
	if _ash_eyes_node != null and is_instance_valid(_ash_eyes_node):
		_ash_eyes_node.queue_free()
	_ash_eyes_node = null
	if plant_food_aura != null:
		plant_food_aura.visible = false
	if _pf_sparkle_overlay != null:
		_pf_sparkle_overlay.visible = false

	if zombie_data != null:
		_zombie_id = zombie_data.id
		_armor_type = zombie_data.armor_type
	else:
		_zombie_id = "normal_zombie"
		_armor_type = "none"

	body_pivot.position = Vector2(0.0, 46.0)
	body_pivot.rotation = 0.0
	body_pivot.scale = Vector2.ONE
	body_pivot.modulate = Color.WHITE
	shadow_node.visible = true
	shadow_node.modulate = Color.WHITE
	shadow_node.scale = Vector2.ONE
	prop_pivot.z_index = 0

	if not _try_build_blender_zombie(_zombie_id, _armor_type):
		if not _try_build_articulated_painted_zombie(_zombie_id, _armor_type):
			if not _try_build_painted_zombie(_zombie_id, _armor_type):
				_build_zombie_artwork(_zombie_id, _armor_type)
	_armor_base_pos = armor_pivot.position
	_armor_base_rot = armor_pivot.rotation
	_apply_parent_material_recursive(body_pivot)
	_update_shader_uniforms()


func is_articulated_puppet() -> bool:
	return _using_articulated_puppet


func is_blender_atlas() -> bool:
	return _using_blender_atlas


func get_blender_sprite() -> AnimatedSprite2D:
	return _blender_sprite


func set_walking(is_walking: bool, speed_scale: float = 1.0) -> void:
	_is_walking = is_walking
	_walk_speed_scale = clampf(speed_scale, 0.25, 3.0)
	if is_walking:
		_is_eating = false
	if _using_blender_atlas and not _is_dead and not _is_vaulting:
		if _is_playing_break_action():
			return
		var walk_act: StringName = _get_walk_action()
		if is_walking:
			if _blender_sprite != null and _blender_sprite.animation != &"Shoot":
				_play_blender_action(walk_act, _walk_speed_scale)
		elif not _is_eating and _blender_sprite != null and (_blender_sprite.animation == &"Walk" or _blender_sprite.animation == &"WalkNoProp"):
			_blender_sprite.speed_scale = 0.35


func set_eating(is_eating: bool) -> void:
	_is_eating = is_eating
	if is_eating:
		_is_walking = false
	if _using_blender_atlas and not _is_dead and not _is_vaulting:
		if _is_playing_break_action():
			_flush_pending_atlas_swap()
		if is_eating:
			_play_blender_action(_get_eat_action(), 1.0)
		else:
			_is_walking = true
			_play_blender_action(_get_walk_action(), _walk_speed_scale)


func play_bite_lunge() -> void:
	if _is_dead or not is_inside_tree():
		return
	if _using_blender_atlas:
		_trigger_crumb_burst(Vector2(-34.0, -32.0), Color(0.84, 1.0, 0.72, 0.96))
		var eat_act: StringName = _get_eat_action()
		if _blender_sprite != null and _blender_sprite.animation != eat_act and not _is_playing_break_action():
			_play_blender_action(eat_act, 1.0)
		return
	_kill_action_tween()
	var base_head_x: float = -4.0 if _using_articulated_puppet else -2.0
	_action_tween = create_tween()
	# Beat 1: Rear back & snap jaw WIDE open in anticipation
	_action_tween.tween_property(torso_pivot, "rotation", -0.04, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_action_tween.parallel().tween_property(head_pivot, "position:x", base_head_x + 3.0, 0.07)
	if _jaw_pivot != null:
		_action_tween.parallel().tween_property(_jaw_pivot, "rotation", -0.56, 0.07)
	# Beat 2: Hard forward chomp crunch + green leaf crumb burst!
	_action_tween.tween_callback(func() -> void:
		_trigger_crumb_burst(Vector2(-34.0, -32.0), Color(0.84, 1.0, 0.72, 0.96))
	)
	_action_tween.tween_property(torso_pivot, "rotation", -0.36, 0.09).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_action_tween.parallel().tween_property(head_pivot, "position:x", base_head_x - 11.0, 0.09)
	if _jaw_pivot != null:
		_action_tween.parallel().tween_property(_jaw_pivot, "rotation", 0.05, 0.09)
	# Beat 3: Chew settle recovery
	_action_tween.tween_property(torso_pivot, "rotation", -0.12, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_action_tween.parallel().tween_property(head_pivot, "position:x", base_head_x, 0.16)
	if _jaw_pivot != null:
		_action_tween.parallel().tween_property(_jaw_pivot, "rotation", -0.18, 0.16)


func play_shoot() -> void:
	if _is_dead or not is_inside_tree():
		return
	if _using_blender_atlas:
		_play_blender_action(&"Shoot", 1.0)
		return
	_kill_action_tween()
	if _using_painted_sprite and not _using_articulated_puppet:
		torso_pivot.scale = Vector2.ONE
		_action_tween = create_tween()
		_action_tween.tween_property(torso_pivot, "rotation", 0.12, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_action_tween.parallel().tween_property(torso_pivot, "scale", Vector2(0.90, 1.12), 0.07)
		_action_tween.tween_property(torso_pivot, "rotation", 0.0, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_action_tween.parallel().tween_property(torso_pivot, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		return
	var base_head_x: float = -4.0 if _using_articulated_puppet else -2.0
	head_pivot.position.x = base_head_x
	head_pivot.scale = Vector2.ONE
	if _pea_snout != null:
		_pea_snout.scale = Vector2.ONE
	_action_tween = create_tween()
	_action_tween.tween_property(head_pivot, "position:x", base_head_x + 10.0, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_action_tween.parallel().tween_property(head_pivot, "scale", Vector2(0.88, 1.15), 0.07)
	if _pea_snout != null:
		_action_tween.parallel().tween_property(_pea_snout, "scale", Vector2(1.28, 1.22), 0.07)
	_action_tween.tween_property(head_pivot, "position:x", base_head_x, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_action_tween.parallel().tween_property(head_pivot, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _pea_snout != null:
		_action_tween.parallel().tween_property(_pea_snout, "scale", Vector2.ONE, 0.14)


func play_vault(duration: float) -> void:
	_ensure_skeleton_nodes()
	if _using_blender_atlas and not _pending_atlas_swap_id.is_empty():
		_flush_pending_atlas_swap()
	_is_vaulting = true
	var dur: float = maxf(duration, 0.35)
	if _using_blender_atlas:
		_play_blender_action(&"Vault", 1.0)
	if not is_inside_tree():
		_prop_lost = true
		prop_pivot.visible = false
		_is_vaulting = false
		return

	_kill_active_tween()
	_active_tween = create_tween()
	# Parabolic leap up and smooth landing while spinning forward over the plant.
	_active_tween.tween_property(body_pivot, "position:y", 46.0 - 94.0, dur * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.parallel().tween_property(body_pivot, "rotation", -0.62, dur * 0.45)
	_active_tween.parallel().tween_property(shadow_node, "scale", Vector2(0.55, 0.55), dur * 0.45)
	_active_tween.tween_property(body_pivot, "position:y", 46.0, dur * 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_active_tween.parallel().tween_property(body_pivot, "rotation", 0.0, dur * 0.55)
	_active_tween.parallel().tween_property(shadow_node, "scale", Vector2.ONE, dur * 0.55)
	_active_tween.tween_callback(_on_vault_finished)


func play_hit_flash() -> void:
	_flash_timer = HIT_FLASH_DURATION
	_hit_recoil_impulse = 1.0
	if armor_pivot != null and armor_pivot.visible and not _armor_broken:
		_hat_rattle_timer = 0.26
	if _using_blender_atlas and not _is_dead and _blender_sprite != null:
		if (_blender_sprite.animation == &"Walk" or _blender_sprite.animation == &"WalkNoProp") and _blender_atlas != null and _blender_atlas.has_action(&"Hit") and not _prop_lost:
			_play_blender_action(&"Hit", 1.0)
	_update_shader_uniforms()


func set_plant_food_glow(enabled: bool) -> void:
	_ensure_skeleton_nodes()
	_has_plant_food_glow = enabled
	if plant_food_aura != null:
		plant_food_aura.visible = enabled
	if _pf_sparkle_overlay != null:
		_pf_sparkle_overlay.visible = enabled
	_update_shader_uniforms()


func set_armor_stage(stage: int, armor_broken: bool) -> void:
	_armor_stage = clampi(stage, 0, 2)
	if _using_articulated_puppet:
		_refresh_articulated_armor_texture()
	if _armor_dent_1 != null:
		_armor_dent_1.visible = (_armor_stage >= 1) and not _using_articulated_puppet
	if _armor_dent_2 != null:
		_armor_dent_2.visible = (_armor_stage >= 2) and not _using_articulated_puppet
	if armor_broken and not _armor_broken:
		_armor_broken = true
		if _using_blender_atlas:
			_spawn_painted_armor_pop_off()
			var swap_target: String = ""
			if _zombie_id == "cone_zombie" or _zombie_id == "bucket_zombie":
				swap_target = "normal_zombie"
			elif _zombie_id == "bucket_polevaulter_zombie":
				swap_target = "polevaulter_zombie"
			if _is_vaulting:
				_pending_atlas_swap_id = swap_target
			elif _blender_atlas != null and _blender_atlas.has_action(&"BucketBreak"):
				_pending_atlas_swap_id = swap_target
				_play_blender_action(&"BucketBreak", 1.0)
			elif not swap_target.is_empty():
				_swap_blender_to_atlas(swap_target)
			if armor_pivot != null:
				armor_pivot.visible = false
		elif _using_articulated_puppet:
			if armor_pivot.visible and armor_pivot.get_child_count() > 0:
				_spawn_pop_off_debris(armor_pivot, Vector2(28.0, -54.0), 5.2)
				armor_pivot.visible = false
		elif _using_painted_sprite:
			_spawn_painted_armor_pop_off()
			if armor_pivot != null:
				armor_pivot.visible = false
			if (_zombie_id == "cone_zombie" or _zombie_id == "bucket_zombie") and _main_sprite != null:
				if ResourceLoader.exists(NORMAL_ZOMBIE_TEX_PATH):
					var norm_res: Resource = ResourceLoader.load(NORMAL_ZOMBIE_TEX_PATH)
					if norm_res is Texture2D:
						_main_sprite.texture = norm_res as Texture2D
		elif armor_pivot.visible:
			_spawn_pop_off_debris(armor_pivot, Vector2(24.0, -48.0), 4.8)
			armor_pivot.visible = false
	elif not armor_broken:
		_armor_broken = false
		armor_pivot.visible = true


func set_second_armor_stage(_stage: int, broken: bool) -> void:
	if not broken:
		return
	if _using_blender_atlas and _blender_atlas != null:
		if _zombie_id == "cherry_paper_zombie":
			_prop_lost = true
		var swap_target: String = "normal_zombie" if _zombie_id == "door_zombie" else ""
		if _blender_atlas.has_action(&"ShieldBreak"):
			_pending_atlas_swap_id = swap_target
			_play_blender_action(&"ShieldBreak", 1.0)
		elif not swap_target.is_empty():
			_swap_blender_to_atlas(swap_target)
		elif _prop_lost:
			_play_blender_action(_get_eat_action() if _is_eating else _get_walk_action(), 1.0 if _is_eating else _walk_speed_scale)


func set_limb_stage(stage: int) -> void:
	var clamped: int = clampi(stage, 0, 2)
	if _using_blender_atlas:
		if clamped >= 1 and _limb_stage < 1:
			_spawn_painted_limb_debris(false)
		if clamped >= 2 and _limb_stage < 2:
			_spawn_painted_limb_debris(true)
		_limb_stage = clamped
		return
	if _using_painted_sprite and not _using_articulated_puppet:
		if clamped >= 1 and _limb_stage < 1:
			_spawn_painted_limb_debris(false)
		if clamped >= 2 and _limb_stage < 2:
			_spawn_painted_limb_debris(true)
		_limb_stage = clamped
		return
	if clamped >= 1 and _limb_stage < 1 and front_arm.visible:
		_spawn_pop_off_debris(front_arm, Vector2(22.0, -28.0), 3.8)
		front_arm.visible = false
	if clamped >= 2 and _limb_stage < 2 and head_pivot.visible:
		_spawn_pop_off_debris(head_pivot, Vector2(34.0, -58.0), 6.2)
		head_pivot.visible = false
	_limb_stage = clamped


func play_death(ash_burned: bool = false) -> void:
	_ensure_skeleton_nodes()
	_is_dead = true
	_is_walking = false
	_is_eating = false
	_kill_all_tweens()

	if ash_burned:
		# On explosive ash-kills, restore silhouette head/front_arm & drop fresh same-tick pop-offs
		# so the iconic charcoal zombie with wide white cartoon eyes always appears!
		if _using_blender_atlas and _blender_sprite != null:
			_blender_sprite.pause()
		head_pivot.visible = true
		front_arm.visible = true
		var d_idx: int = _debris_entries.size() - 1
		while d_idx >= 0:
			var entry: Dictionary = _debris_entries[d_idx]
			if _as_float(entry.get("age", 1.0), 1.0) < 0.05:
				var raw_dn: Variant = entry.get("node", null)
				if raw_dn is Node2D and is_instance_valid(raw_dn as Node2D):
					(raw_dn as Node2D).queue_free()
				_debris_entries.remove_at(d_idx)
			d_idx -= 1
		if _hit_material != null:
			_hit_material.set_shader_parameter(&"_AshAmount", 1.0)
			_hit_material.set_shader_parameter(&"_Brightness", 1.0)
			_hit_material.set_shader_parameter(&"_FlashMix", 0.0)
		_spawn_ash_cartoon_eyes()
		if is_inside_tree():
			_active_tween = create_tween()
			# Iconic PvZ stunned charcoal pause + quick cartoon blink before crumbling to ash!
			_active_tween.tween_interval(0.18)
			if _ash_eyes_node != null:
				_active_tween.tween_property(_ash_eyes_node, "scale:y", 0.12, 0.04)
				_active_tween.tween_property(_ash_eyes_node, "scale:y", 1.0, 0.05)
			_active_tween.tween_interval(0.12)
			_active_tween.tween_callback(func() -> void:
				_trigger_crumb_burst(Vector2(0.0, 18.0), Color(0.28, 0.26, 0.26, 0.90))
			)
			_active_tween.tween_property(body_pivot, "scale", Vector2(1.22, 0.09), 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			_active_tween.parallel().tween_property(body_pivot, "modulate:a", 0.0, 0.36)
			_active_tween.parallel().tween_property(shadow_node, "modulate:a", 0.0, 0.34)
	else:
		if _using_blender_atlas:
			_play_blender_action(&"Death", 1.0)
			if is_inside_tree():
				_active_tween = create_tween()
				_active_tween.tween_interval(0.46)
				_active_tween.tween_callback(func() -> void:
					_trigger_crumb_burst(Vector2(24.0, 32.0), Color(0.76, 0.72, 0.64, 0.78))
				)
				_active_tween.tween_property(body_pivot, "modulate:a", 0.0, 0.34)
				_active_tween.parallel().tween_property(shadow_node, "modulate:a", 0.0, 0.32)
			return
		if is_inside_tree():
			_active_tween = create_tween()
			# Weighty stumble-back, limp arms, and bounce collapse with turf dust puff!
			_active_tween.tween_property(body_pivot, "rotation", -0.14, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_active_tween.tween_property(body_pivot, "rotation", 1.52, 0.38).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			_active_tween.parallel().tween_property(body_pivot, "position:y", 54.0, 0.38)
			_active_tween.parallel().tween_property(back_arm, "rotation", 0.65, 0.26)
			_active_tween.parallel().tween_property(front_arm, "rotation", 0.85, 0.26)
			_active_tween.tween_callback(func() -> void:
				_trigger_crumb_burst(Vector2(24.0, 32.0), Color(0.76, 0.72, 0.64, 0.78))
			)
			_active_tween.tween_property(body_pivot, "modulate:a", 0.0, 0.34)
			_active_tween.parallel().tween_property(shadow_node, "modulate:a", 0.0, 0.32)


func _process(delta: float) -> void:
	_anim_time += delta

	# Always tick airborne parabolic debris and crumb bursts (even after zombie death!)
	_tick_debris(delta)
	if _chomp_crumb_timer > 0.0 and _chomp_crumb_sprite != null:
		_chomp_crumb_timer = maxf(_chomp_crumb_timer - delta, 0.0)
		var ct: float = 1.0 - (_chomp_crumb_timer / 0.28)
		var c_sc: float = lerpf(0.16, 0.46, clampf(ct * 1.3, 0.0, 1.0))
		_chomp_crumb_sprite.scale = Vector2(c_sc, c_sc)
		_chomp_crumb_sprite.position = _chomp_crumb_origin + Vector2(-14.0 * ct, -12.0 * ct + 34.0 * ct * ct)
		_chomp_crumb_sprite.modulate.a = clampf(1.0 - ct * ct, 0.0, 1.0)
		if _chomp_crumb_timer <= 0.0:
			_chomp_crumb_sprite.visible = false

	if _flash_timer > 0.0:
		_flash_timer = maxf(_flash_timer - delta, 0.0)
		_update_shader_uniforms()
	elif _has_plant_food_glow and not _is_dead:
		_update_shader_uniforms()

	if _hit_recoil_impulse > 0.0:
		_hit_recoil_impulse = maxf(_hit_recoil_impulse - delta * 5.6, 0.0)

	if _hat_rattle_timer > 0.0:
		_hat_rattle_timer = maxf(_hat_rattle_timer - delta, 0.0)
		if armor_pivot != null and armor_pivot.visible:
			var rt: float = _hat_rattle_timer / 0.26
			armor_pivot.rotation = _armor_base_rot + sin(_anim_time * 58.0) * 0.26 * rt
			armor_pivot.position = _armor_base_pos + Vector2(sin(_anim_time * 42.0) * 2.5 * rt, -absf(sin(_anim_time * 34.0)) * 7.5 * rt)
	elif armor_pivot != null and armor_pivot.visible and not _is_dead:
		armor_pivot.rotation = _armor_base_rot
		armor_pivot.position = _armor_base_pos

	if _has_plant_food_glow and not _is_dead and _pf_sparkle_overlay != null:
		_pf_sparkle_overlay.elapsed = _anim_time
		_pf_sparkle_overlay.queue_redraw()

	if _is_dead or _is_vaulting:
		return

	if _using_blender_atlas:
		if _blender_sprite != null:
			_blender_sprite.position.x = _hit_recoil_impulse * 4.0
		return

	var recoil_head_kick: float = _hit_recoil_impulse * 0.22
	var recoil_torso_kick: float = _hit_recoil_impulse * 0.08

	if _using_painted_sprite and not _using_articulated_puppet:
		if _is_eating:
			var chomp_s: float = sin(_anim_time * 11.0 + _anim_phase)
			body_pivot.position.y = 46.0 - absf(chomp_s) * 2.4
			if _action_tween == null or not _action_tween.is_valid():
				torso_pivot.rotation = -0.10 + chomp_s * 0.075 + recoil_torso_kick
				torso_pivot.scale = Vector2(1.0 + chomp_s * 0.035, 1.0 - chomp_s * 0.035)
		elif _is_walking:
			var s_freq: float = (5.4 if _zombie_id != "polevaulter_zombie" else 8.8) * _walk_speed_scale
			var step: float = sin(_anim_time * s_freq + _anim_phase)
			var lift_s: float = absf(cos(_anim_time * s_freq + _anim_phase))
			body_pivot.position.y = 46.0 - lift_s * 5.6
			torso_pivot.rotation = -0.05 + step * 0.072 + (0.08 if _limb_stage >= 1 else 0.0) + recoil_torso_kick
			torso_pivot.scale = Vector2(1.0 + lift_s * 0.028, 1.0 - lift_s * 0.028)
		else:
			var idle_s: float = sin(_anim_time * 2.2 + _anim_phase)
			body_pivot.position.y = 46.0
			torso_pivot.rotation = idle_s * 0.035 + recoil_torso_kick
			torso_pivot.scale = Vector2(1.0 + idle_s * 0.018, 1.0 - idle_s * 0.018)
		return

	if _flag_sprite != null:
		_flag_sprite.rotation = sin(_anim_time * 6.8 + _anim_phase) * 0.09
		_flag_sprite.skew = sin(_anim_time * 8.6 + _anim_phase) * 0.08

	if _flag_cloth != null:
		var wave: float = sin(_anim_time * 7.5 + _anim_phase) * 5.0
		_flag_cloth.polygon = PackedVector2Array([
			Vector2(0.0, -24.0),
			Vector2(-20.0, -22.0 + wave * 0.5),
			Vector2(-44.0, -26.0 + wave),
			Vector2(-36.0, -10.0 + wave * 0.7),
			Vector2(-44.0, 5.0 + wave),
			Vector2(-18.0, 3.0 + wave * 0.4),
			Vector2(0.0, 6.0),
		])

	var action_busy: bool = (_action_tween != null and _action_tween.is_valid())
	if _is_eating:
		var chomp: float = sin(_anim_time * 11.8 + _anim_phase)
		if not action_busy:
			torso_pivot.rotation = -0.16 + chomp * 0.10 + recoil_torso_kick
			head_pivot.rotation = -0.08 + sin(_anim_time * 11.8 + _anim_phase - 0.35) * 0.12 + recoil_head_kick
			if _jaw_pivot != null:
				_jaw_pivot.rotation = -0.38 * (0.5 + 0.5 * chomp)
		back_arm.rotation = -0.48 + chomp * 0.30
		front_arm.rotation = -0.38 - chomp * 0.32
		back_leg.rotation = 0.08
		back_leg.scale = Vector2.ONE
		back_leg.position.y = 0.0
		front_leg.rotation = -0.08
		front_leg.scale = Vector2.ONE
		front_leg.position.y = 0.0
		body_pivot.position.y = 46.0 - absf(chomp) * 2.2
	elif _is_walking:
		var is_athlete: bool = (_zombie_id == "polevaulter_zombie")
		var stride_freq: float = (4.8 if not is_athlete else 8.8) * _walk_speed_scale
		var p: float = fposmod(_anim_time * stride_freq + _anim_phase, TAU)
		# Authentic asymmetric PvZ2 shambling limp (skewed swing + heavy grounded drag!)
		var limp_front: float = sin(p) + (0.26 * sin(2.0 * p - 0.55) if not is_athlete else 0.10 * sin(2.0 * p))
		var limp_back: float = sin(p + PI) + (0.26 * sin(2.0 * p + 0.35) if not is_athlete else 0.10 * sin(2.0 * p + PI))
		var stumble_boost: float = 0.10 if _limb_stage >= 2 else 0.0
		var stride_amp: float = (0.48 if is_athlete else 0.38) + stumble_boost
		front_leg.rotation = -limp_front * stride_amp
		back_leg.rotation = -limp_back * stride_amp

		# Subtle knee-compression & foot-lift during swing phase so steps feel grounded
		var front_lift: float = maxf(0.0, cos(p))
		var back_lift: float = maxf(0.0, cos(p + PI))
		front_leg.scale = Vector2(1.0 + front_lift * 0.03, 1.0 - front_lift * 0.10)
		front_leg.position.y = -front_lift * (5.5 if is_athlete else 3.8)
		back_leg.scale = Vector2(1.0 + back_lift * 0.03, 1.0 - back_lift * 0.10)
		back_leg.position.y = -back_lift * (5.5 if is_athlete else 3.8)

		# Heavy foot-plant body dip + forward hunch
		var step_bob: float = absf(sin(p)) * (7.5 if is_athlete else 6.2) - maxf(0.0, cos(2.0 * p)) * 1.8
		body_pivot.position.y = 46.0 - step_bob
		var base_hunch: float = -0.18 if is_athlete else (-0.20 if _limb_stage >= 2 else -0.09)
		if not action_busy:
			torso_pivot.rotation = base_hunch + limp_front * 0.095 + (0.06 if _limb_stage >= 1 else 0.0) + recoil_torso_kick
			# Loose-neck lagging head bob (+0.52 rad lag behind torso!)
			head_pivot.rotation = -0.05 + sin(p - 0.52) * 0.145 + recoil_head_kick
		back_arm.rotation = (-0.28 if not is_athlete else -0.42) + sin(p + 0.45) * 0.28
		front_arm.rotation = (-0.20 if not is_athlete else -0.30) + sin(p - 0.85) * 0.30
		if _jaw_pivot != null:
			_jaw_pivot.rotation = -0.08 - absf(sin(p - 0.3)) * 0.14
	else:
		var idle_sway: float = sin(_anim_time * 2.3 + _anim_phase)
		body_pivot.position.y = 46.0
		back_leg.scale = Vector2.ONE
		back_leg.position.y = 0.0
		front_leg.scale = Vector2.ONE
		front_leg.position.y = 0.0
		torso_pivot.rotation = idle_sway * 0.045 + recoil_torso_kick
		head_pivot.rotation = sin(_anim_time * 2.3 + _anim_phase - 0.5) * 0.07 + recoil_head_kick
		back_arm.rotation = -0.12 + idle_sway * 0.07
		front_arm.rotation = -0.08 - idle_sway * 0.07
		if _jaw_pivot != null:
			_jaw_pivot.rotation = -0.05 - absf(idle_sway) * 0.07


func _on_vault_finished() -> void:
	_is_vaulting = false
	_prop_lost = true
	prop_pivot.visible = false
	body_pivot.position.y = 46.0
	body_pivot.rotation = 0.0
	shadow_node.scale = Vector2.ONE
	if _using_blender_atlas and not _is_dead:
		if not _pending_atlas_swap_id.is_empty():
			_flush_pending_atlas_swap()
		else:
			_play_blender_action(_get_walk_action(), _walk_speed_scale)


func _ensure_skeleton_nodes() -> void:
	if rig_root != null:
		return

	rig_root = Node2D.new()
	rig_root.name = "RigRoot"
	add_child(rig_root)

	shadow_node = Node2D.new()
	shadow_node.name = "Shadow"
	shadow_node.position = Vector2(0.0, 46.0)
	if ResourceLoader.exists(SOFT_SHADOW_TEX_PATH):
		var sh_res: Resource = ResourceLoader.load(SOFT_SHADOW_TEX_PATH)
		if sh_res is Texture2D:
			var sh_sprite: Sprite2D = Sprite2D.new()
			sh_sprite.name = "SoftShadowSprite"
			sh_sprite.texture = sh_res as Texture2D
			sh_sprite.scale = Vector2(0.58, 0.48)
			shadow_node.add_child(sh_sprite)
	if shadow_node.get_child_count() == 0:
		shadow_node.add_child(_make_ellipse_poly(Vector2.ZERO, 34.0, 12.0, Color(0.05, 0.14, 0.04, 0.36), 18))
	rig_root.add_child(shadow_node)

	_pf_aura_material = ShaderMaterial.new()
	_pf_aura_material.shader = FUSION_AURA_SHADER
	_pf_aura_material.set_shader_parameter(&"_Mode", 1)
	_pf_aura_material.set_shader_parameter(&"_AuraColor", Color(0.18, 1.0, 0.36, 0.94))
	_pf_aura_material.set_shader_parameter(&"_CoreColor", Color(0.76, 1.0, 0.80, 1.0))
	_pf_aura_material.set_shader_parameter(&"_PulseSpeed", 4.6)
	_pf_aura_material.set_shader_parameter(&"_Intensity", 1.32)

	plant_food_aura = ColorRect.new()
	plant_food_aura.name = "PlantFoodAura"
	plant_food_aura.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plant_food_aura.position = Vector2(-68.0, -96.0)
	plant_food_aura.size = Vector2(136.0, 152.0)
	plant_food_aura.material = _pf_aura_material
	plant_food_aura.visible = false
	rig_root.add_child(plant_food_aura)

	_pf_sparkle_overlay = _PlantFoodSparkleOverlay.new()
	_pf_sparkle_overlay.name = "PlantFoodSparkles"
	_pf_sparkle_overlay.z_index = 6
	_pf_sparkle_overlay.visible = false
	rig_root.add_child(_pf_sparkle_overlay)

	_hit_material = ShaderMaterial.new()
	_hit_material.shader = HIT_FLASH_SHADER

	body_pivot = Node2D.new()
	body_pivot.name = "BodyPivot"
	body_pivot.position = Vector2(0.0, 46.0)
	body_pivot.material = _hit_material
	rig_root.add_child(body_pivot)

	legs_pivot = Node2D.new()
	legs_pivot.name = "LegsPivot"
	legs_pivot.position = Vector2(0.0, -34.0)
	body_pivot.add_child(legs_pivot)

	back_leg = Node2D.new()
	back_leg.name = "BackLeg"
	back_leg.position = Vector2(6.0, 0.0)
	legs_pivot.add_child(back_leg)

	front_leg = Node2D.new()
	front_leg.name = "FrontLeg"
	front_leg.position = Vector2(-6.0, 0.0)
	legs_pivot.add_child(front_leg)

	torso_pivot = Node2D.new()
	torso_pivot.name = "TorsoPivot"
	torso_pivot.position = Vector2(0.0, -34.0)
	body_pivot.add_child(torso_pivot)

	back_arm = Node2D.new()
	back_arm.name = "BackArm"
	back_arm.position = Vector2(-8.0, -36.0)
	torso_pivot.add_child(back_arm)

	prop_pivot = Node2D.new()
	prop_pivot.name = "PropPivot"
	prop_pivot.position = Vector2(-18.0, -28.0)
	torso_pivot.add_child(prop_pivot)

	head_pivot = Node2D.new()
	head_pivot.name = "HeadPivot"
	head_pivot.position = Vector2(-2.0, -52.0)
	torso_pivot.add_child(head_pivot)

	armor_pivot = Node2D.new()
	armor_pivot.name = "ArmorPivot"
	armor_pivot.position = Vector2(0.0, -20.0)
	head_pivot.add_child(armor_pivot)

	front_arm = Node2D.new()
	front_arm.name = "FrontArm"
	front_arm.position = Vector2(8.0, -34.0)
	torso_pivot.add_child(front_arm)

	muzzle_marker = Marker2D.new()
	muzzle_marker.name = "MuzzleMarker"
	muzzle_marker.position = Vector2(-46.0, -56.0)
	rig_root.add_child(muzzle_marker)

	vfx_anchor = Marker2D.new()
	vfx_anchor.name = "VfxAnchor"
	vfx_anchor.position = Vector2(0.0, -24.0)
	rig_root.add_child(vfx_anchor)

	_chomp_crumb_sprite = Sprite2D.new()
	_chomp_crumb_sprite.name = "ChompCrumbSprite"
	_chomp_crumb_sprite.z_index = 7
	_chomp_crumb_sprite.visible = false
	var cb_tex: Texture2D = _load_part_tex(DIRT_CRUMBS_TEX_PATH)
	if cb_tex != null:
		_chomp_crumb_sprite.texture = cb_tex
	rig_root.add_child(_chomp_crumb_sprite)


func _clear_visual_layers() -> void:
	for container: Node2D in [back_leg, front_leg, back_arm, front_arm, armor_pivot, prop_pivot]:
		for child: Node in container.get_children():
			child.queue_free()
	for child: Node in torso_pivot.get_children():
		if child != back_arm and child != front_arm and child != head_pivot and child != prop_pivot:
			child.queue_free()
	for child: Node in head_pivot.get_children():
		if child != armor_pivot:
			child.queue_free()
	for child: Node in body_pivot.get_children():
		if child != legs_pivot and child != torso_pivot:
			child.queue_free()
	front_arm.visible = true
	head_pivot.visible = true
	armor_pivot.visible = true
	armor_pivot.position = Vector2(0.0, -20.0)
	armor_pivot.rotation = 0.0
	prop_pivot.visible = true
	torso_pivot.rotation = 0.0
	head_pivot.position = Vector2(-2.0, -52.0)
	head_pivot.rotation = 0.0
	head_pivot.scale = Vector2.ONE


func _update_shader_uniforms() -> void:
	if _hit_material == null:
		return
	var brightness: float = 1.0
	var flash_mix: float = 0.0
	if _flash_timer > 0.0:
		brightness = clampf(15.0 * _flash_timer + 1.0, 1.0, 4.0)
		flash_mix = clampf((_flash_timer / HIT_FLASH_DURATION) * 0.45, 0.0, 0.48)
	_hit_material.set_shader_parameter(&"_Brightness", brightness)
	_hit_material.set_shader_parameter(&"_FlashMix", flash_mix)
	if _has_plant_food_glow and not _is_dead:
		var glow_pulse: float = 0.5 + 0.5 * sin(_anim_time * 5.8)
		var pf_tint: Color = Color(0.72, 1.0, 0.76, 1.0).lerp(Color(0.46, 1.0, 0.56, 1.0), glow_pulse)
		_hit_material.set_shader_parameter(&"_TintColor", pf_tint)
		if _flash_timer <= 0.0:
			_hit_material.set_shader_parameter(&"_Brightness", 1.12 + glow_pulse * 0.22)
	else:
		_hit_material.set_shader_parameter(&"_TintColor", Color.WHITE)
	if not _is_dead:
		_hit_material.set_shader_parameter(&"_AshAmount", 0.0)


func _kill_active_tween() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null


func _kill_action_tween() -> void:
	if _action_tween != null and _action_tween.is_valid():
		_action_tween.kill()
	_action_tween = null


func _kill_all_tweens() -> void:
	_kill_active_tween()
	_kill_action_tween()


func _clear_debris_nodes() -> void:
	for entry: Dictionary in _debris_entries:
		var raw_node: Variant = entry.get("node", null)
		if raw_node is Node2D and is_instance_valid(raw_node as Node2D):
			(raw_node as Node2D).queue_free()
	_debris_entries.clear()


func _trigger_crumb_burst(origin_pos: Vector2, tint: Color) -> void:
	if _chomp_crumb_sprite == null or _chomp_crumb_sprite.texture == null:
		return
	_chomp_crumb_origin = origin_pos
	_chomp_crumb_timer = 0.28
	_chomp_crumb_sprite.position = origin_pos
	_chomp_crumb_sprite.rotation = fmod(_anim_time * 11.3 + _anim_phase, TAU)
	_chomp_crumb_sprite.scale = Vector2(0.16, 0.16)
	_chomp_crumb_sprite.modulate = tint
	_chomp_crumb_sprite.visible = true


func _spawn_ash_cartoon_eyes() -> void:
	if _ash_eyes_node != null and is_instance_valid(_ash_eyes_node):
		_ash_eyes_node.queue_free()
	if not head_pivot.visible:
		return
	_ash_eyes_node = Node2D.new()
	_ash_eyes_node.name = "AshCartoonEyes"
	_ash_eyes_node.position = Vector2(-10.0, -24.0)
	_ash_eyes_node.z_index = 8
	_ash_eyes_node.use_parent_material = false
	# Iconic wide bewildered white cartoon eyes floating on top of the charcoal silhouette!
	var left_eye: Polygon2D = _make_ellipse_poly(Vector2(-7.0, 0.0), 7.2, 8.4, Color(0.99, 0.99, 0.96, 1.0), 16)
	left_eye.use_parent_material = false
	_ash_eyes_node.add_child(left_eye)
	var left_pupil: Polygon2D = _make_ellipse_poly(Vector2(-8.5, 0.5), 2.3, 2.3, Color(0.05, 0.05, 0.06, 1.0), 10)
	left_pupil.use_parent_material = false
	_ash_eyes_node.add_child(left_pupil)
	var right_eye: Polygon2D = _make_ellipse_poly(Vector2(7.0, -1.0), 6.2, 7.2, Color(0.99, 0.99, 0.96, 1.0), 16)
	right_eye.use_parent_material = false
	_ash_eyes_node.add_child(right_eye)
	var right_pupil: Polygon2D = _make_ellipse_poly(Vector2(5.5, -0.5), 2.0, 2.0, Color(0.05, 0.05, 0.06, 1.0), 10)
	right_pupil.use_parent_material = false
	_ash_eyes_node.add_child(right_pupil)
	head_pivot.add_child(_ash_eyes_node)


func _tick_debris(delta: float) -> void:
	if _debris_entries.is_empty():
		return
	var idx: int = _debris_entries.size() - 1
	while idx >= 0:
		var entry: Dictionary = _debris_entries[idx]
		var raw_node: Variant = entry.get("node", null)
		if not (raw_node is Node2D) or not is_instance_valid(raw_node as Node2D):
			_debris_entries.remove_at(idx)
			idx -= 1
			continue
		var node: Node2D = raw_node as Node2D
		var vel_raw: Variant = entry.get("vel", Vector2.ZERO)
		var vel: Vector2 = (vel_raw as Vector2) if (vel_raw is Vector2) else Vector2.ZERO
		var ang_vel: float = _as_float(entry.get("ang_vel", 0.0), 0.0)
		var age: float = _as_float(entry.get("age", 0.0), 0.0) + delta
		var lifetime: float = _as_float(entry.get("lifetime", 0.85), 0.85)
		var ground_y: float = _as_float(entry.get("ground_y", DEBRIS_GROUND_Y), DEBRIS_GROUND_Y)

		vel.y += DEBRIS_GRAVITY * delta
		node.position += vel * delta
		node.rotation += ang_vel * delta

		# Realistic grass bounce with restitution & spin friction!
		if node.position.y >= ground_y:
			node.position.y = ground_y
			if absf(vel.y) > 45.0:
				vel.y = -absf(vel.y) * 0.36
				vel.x *= 0.62
				ang_vel *= 0.52
			else:
				vel.y = 0.0
				vel.x *= maxf(0.0, 1.0 - delta * 6.5)
				ang_vel *= maxf(0.0, 1.0 - delta * 8.0)

		var fade_start: float = lifetime - 0.26
		if age > fade_start:
			node.modulate.a = clampf(1.0 - (age - fade_start) / 0.26, 0.0, 1.0)

		entry["vel"] = vel
		entry["ang_vel"] = ang_vel
		entry["age"] = age
		if age >= lifetime:
			node.queue_free()
			_debris_entries.remove_at(idx)
		idx -= 1


func get_active_debris_count() -> int:
	return _debris_entries.size()


func _as_float(val: Variant, fallback: float) -> float:
	if val is float:
		return val as float
	if val is int:
		return float(val as int)
	return fallback


func _apply_parent_material_recursive(node: Node) -> void:
	for child: Node in node.get_children():
		if child is CanvasItem:
			(child as CanvasItem).use_parent_material = true
		_apply_parent_material_recursive(child)


# ------------------------------------------------------------------------------
# Blender 5.3.1 Trimmed Sprite-Sheet Atlas Zombie Builder (Zero-Jitter Pivot)
# ------------------------------------------------------------------------------

func _try_build_blender_zombie(zombie_id: String, _armor_type: String) -> bool:
	var atlas_data: BlenderCharacterAtlas = BlenderAtlasCache.get_character_atlas(zombie_id)
	if atlas_data == null or atlas_data.sprite_frames == null:
		return false

	_using_blender_atlas = true
	_blender_atlas = atlas_data
	_blender_default_action = StringName(atlas_data.default_action)
	if not atlas_data.has_action(_blender_default_action):
		_blender_default_action = &"Walk"
	# Preserve authentic PvZ2 zombie height (~156-175px tall on 175px lane from 256px Blender render)
	_blender_display_scale = 0.94 / maxf(atlas_data.runtime_scale, 0.25)

	# Keep head_pivot positioned over head region so AshCartoonEyes align on explosive kills!
	torso_pivot.position = Vector2(0.0, -48.0)
	head_pivot.position = Vector2(-4.0, -56.0)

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
	body_pivot.add_child(_blender_sprite)
	# Keep torso_pivot/head_pivot layered above _blender_sprite so AshCartoonEyes stay on top!
	body_pivot.move_child(_blender_sprite, 0)

	_play_blender_action(_blender_default_action, _walk_speed_scale)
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


func _is_playing_break_action() -> bool:
	if _blender_sprite == null:
		return false
	var cur: StringName = _blender_sprite.animation
	return cur == &"BucketBreak" or cur == &"ShieldBreak"


func _get_walk_action() -> StringName:
	if _prop_lost and _blender_atlas != null and _blender_atlas.has_action(&"WalkNoProp"):
		return &"WalkNoProp"
	return _blender_default_action


func _get_eat_action() -> StringName:
	if _prop_lost and _blender_atlas != null and _blender_atlas.has_action(&"EatNoProp"):
		return &"EatNoProp"
	return &"Eat"


func _flush_pending_atlas_swap() -> void:
	if _pending_atlas_swap_id.is_empty():
		return
	var target: String = _pending_atlas_swap_id
	_pending_atlas_swap_id = ""
	_swap_blender_to_atlas(target)


func _on_blender_animation_finished() -> void:
	if _blender_sprite == null or _blender_atlas == null or _is_dead:
		return
	var cur: StringName = _blender_sprite.animation
	if cur == &"BucketBreak" or cur == &"ShieldBreak":
		if not _pending_atlas_swap_id.is_empty():
			_flush_pending_atlas_swap()
			return
	if not _blender_atlas.sprite_frames.get_animation_loop(cur):
		var eat_act: StringName = _get_eat_action()
		if _is_eating and _blender_atlas.has_action(eat_act):
			_play_blender_action(eat_act, 1.0)
		else:
			_play_blender_action(_get_walk_action(), _walk_speed_scale)


func _swap_blender_to_unarmored_base() -> void:
	_swap_blender_to_atlas("normal_zombie")


func _swap_blender_to_atlas(target_id: String) -> void:
	var base_atlas: BlenderCharacterAtlas = BlenderAtlasCache.get_character_atlas(target_id)
	if base_atlas == null or base_atlas.sprite_frames == null or _blender_sprite == null:
		return
	_blender_atlas = base_atlas
	_blender_default_action = StringName(base_atlas.default_action)
	if not base_atlas.has_action(_blender_default_action):
		_blender_default_action = &"Walk"
	_blender_display_scale = 0.94 / maxf(base_atlas.runtime_scale, 0.25)
	_blender_sprite.sprite_frames = base_atlas.sprite_frames
	_blender_sprite.offset = -base_atlas.pivot
	_blender_sprite.scale = Vector2(_blender_display_scale, _blender_display_scale)
	var eat_act: StringName = _get_eat_action()
	if _is_eating and base_atlas.has_action(eat_act):
		_play_blender_action(eat_act, 1.0)
	else:
		_play_blender_action(_get_walk_action(), _walk_speed_scale)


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
# Articulated Multi-Part PopAnim Painted Zombie Puppet Builder (All 8 Species)
# ------------------------------------------------------------------------------

func _load_part_tex(rel_path: String) -> Texture2D:
	if not ResourceLoader.exists(rel_path):
		return null
	var res: Resource = ResourceLoader.load(rel_path)
	if res is Texture2D:
		var t: Texture2D = res as Texture2D
		if t.get_width() > 0 and t.get_height() > 0:
			return t
	return null


func _make_part_sprite(node_name: String, tex: Texture2D, target_dim: float, pos: Vector2, fit_height: bool = true, tint: Color = Color.WHITE) -> Sprite2D:
	var sp: Sprite2D = Sprite2D.new()
	sp.name = node_name
	sp.texture = tex
	sp.centered = true
	var denom: float = float(tex.get_height()) if fit_height else float(tex.get_width())
	var sc: float = target_dim / maxf(denom, 1.0)
	sp.scale = Vector2(sc, sc)
	sp.position = pos
	sp.modulate = tint
	return sp


func _try_build_articulated_painted_zombie(zombie_id: String, armor_type: String) -> bool:
	var is_athlete: bool = (zombie_id == "polevaulter_zombie")
	var torso_tex: Texture2D = _load_part_tex(PARTS_DIR + ("polevaulter_torso.png" if is_athlete else "torso.png"))
	var leg_tex: Texture2D = _load_part_tex(PARTS_DIR + ("polevaulter_leg.png" if is_athlete else "leg.png"))
	var front_arm_tex: Texture2D = _load_part_tex(PARTS_DIR + ("polevaulter_arm.png" if is_athlete else "front_arm.png"))
	var back_arm_tex: Texture2D = _load_part_tex(PARTS_DIR + ("polevaulter_arm.png" if is_athlete else "back_arm.png"))
	if torso_tex == null or leg_tex == null or front_arm_tex == null or back_arm_tex == null:
		return false

	# Validate all species-specific head/jaw/armor/prop textures up front so missing parts
	# cleanly fall back to single-sprite rendering without leaving half-assembled zombies.
	var head_tex: Texture2D = null
	var jaw_tex: Texture2D = null
	var flag_tex: Texture2D = null
	var pole_tex: Texture2D = null
	var cone_tex: Texture2D = null
	var bucket_tex: Texture2D = null

	match zombie_id:
		"polevaulter_zombie":
			head_tex = _load_part_tex(PARTS_DIR + "polevaulter_head.png")
			pole_tex = _load_part_tex(PARTS_DIR + "vault_pole.png")
			if head_tex == null or pole_tex == null:
				return false
		"peashooter_zombie":
			head_tex = _load_part_tex(PARTS_DIR + "peashooter_head.png")
			if head_tex == null:
				return false
		"wall_nut_zombie":
			head_tex = _load_part_tex(PARTS_DIR + "wall_nut_head.png")
			if head_tex == null:
				return false
		"cherry_nut_zombie":
			head_tex = _load_part_tex(PARTS_DIR + "cherry_nut_head.png")
			if head_tex == null:
				return false
		_:
			head_tex = _load_part_tex(PARTS_DIR + "head_upper.png")
			jaw_tex = _load_part_tex(PARTS_DIR + "jaw.png")
			if head_tex == null or jaw_tex == null:
				return false

	if zombie_id == "flag_zombie":
		flag_tex = _load_part_tex(PARTS_DIR + "flag_prop.png")
		if flag_tex == null:
			return false
	if armor_type == "cone" or zombie_id == "cone_zombie":
		cone_tex = _load_part_tex(PARTS_DIR + "cone_hat.png")
		if cone_tex == null:
			return false
	elif armor_type == "bucket" or zombie_id == "bucket_zombie":
		bucket_tex = _load_part_tex(PARTS_DIR + "bucket_hat.png")
		if bucket_tex == null:
			return false

	_using_articulated_puppet = true
	_using_painted_sprite = true

	# Tune skeleton joint positions for cohesive PvZ2 puppet proportions (feet at BodyPivot y = 0).
	legs_pivot.position = Vector2(0.0, -52.0)
	back_leg.position = Vector2(10.0, 0.0)
	front_leg.position = Vector2(-5.0, 0.0)
	torso_pivot.position = Vector2(0.0, -48.0)
	back_arm.position = Vector2(-12.0, -40.0)
	front_arm.position = Vector2(12.0, -38.0)
	head_pivot.position = Vector2(-4.0, -54.0)

	# 1. Articulated stepping legs
	back_leg.add_child(_make_part_sprite("BackLegSprite", leg_tex, 56.0, Vector2(-4.0, 26.0), true, Color(0.84, 0.84, 0.88, 1.0)))
	front_leg.add_child(_make_part_sprite("FrontLegSprite", leg_tex, 58.0, Vector2(-4.0, 26.0), true, Color.WHITE))

	# 2. Back arm reaching left (behind torso)
	var back_arm_tint: Color = Color(0.84, 0.84, 0.88, 1.0) if is_athlete else Color.WHITE
	back_arm.add_child(_make_part_sprite("BackArmSprite", back_arm_tex, 56.0, Vector2(-22.0, 8.0), false, back_arm_tint))

	# 3. Torso coat / tracksuit layered cleanly between BackArm/PropPivot and HeadPivot/FrontArm
	var torso_sp: Sprite2D = _make_part_sprite("TorsoSprite", torso_tex, 64.0, Vector2(2.0, -24.0), true)
	torso_pivot.add_child(torso_sp)
	torso_pivot.move_child(torso_sp, back_arm.get_index() + 1)
	_main_sprite = torso_sp

	# 4. Props (Wave Flag or Vaulting Pole)
	if flag_tex != null:
		prop_pivot.position = Vector2(-42.0, -34.0)
		prop_pivot.z_index = 0
		_flag_sprite = _make_part_sprite("FlagSprite", flag_tex, 114.0, Vector2(6.0, -30.0), true)
		prop_pivot.add_child(_flag_sprite)
	elif pole_tex != null:
		prop_pivot.position = Vector2(-10.0, -24.0)
		prop_pivot.z_index = 2
		var pole_sp: Sprite2D = _make_part_sprite("VaultPoleSprite", pole_tex, 152.0, Vector2(-22.0, 2.0), false)
		pole_sp.rotation = -0.14
		prop_pivot.add_child(pole_sp)

	# 5. Head + Hinged Chomping Jaw (or Hybrid / Polevaulter Head)
	match zombie_id:
		"polevaulter_zombie":
			_head_sprite = _make_part_sprite("HeadSprite", head_tex, 64.0, Vector2(0.0, -24.0), true)
			head_pivot.add_child(_head_sprite)
		"peashooter_zombie":
			_head_sprite = _make_part_sprite("HeadSprite", head_tex, 56.0, Vector2(-10.0, -22.0), true)
			head_pivot.add_child(_head_sprite)
			muzzle_marker.position = Vector2(-50.0, -56.0)
		"wall_nut_zombie":
			_head_sprite = _make_part_sprite("HeadSprite", head_tex, 62.0, Vector2(-2.0, -26.0), true)
			head_pivot.add_child(_head_sprite)
		"cherry_nut_zombie":
			_head_sprite = _make_part_sprite("HeadSprite", head_tex, 66.0, Vector2(-2.0, -28.0), true)
			head_pivot.add_child(_head_sprite)
		_:
			_jaw_pivot = Node2D.new()
			_jaw_pivot.name = "JawPivot"
			_jaw_pivot.position = Vector2(10.0, -4.0)
			head_pivot.add_child(_jaw_pivot)
			_jaw_pivot.add_child(_make_part_sprite("JawSprite", jaw_tex, 42.0, Vector2(-16.0, 6.0), false))
			_head_sprite = _make_part_sprite("HeadSprite", head_tex, 54.0, Vector2(-5.0, -22.0), true)
			head_pivot.add_child(_head_sprite)

	# Keep ArmorPivot layered strictly on top of HeadSprite!
	head_pivot.move_child(armor_pivot, head_pivot.get_child_count() - 1)

	# 6. Detachable Painted Headgear (Traffic Cone / Metal Bucket)
	if cone_tex != null:
		armor_pivot.position = Vector2(-4.0, -33.0)
		_armor_sprite = _make_part_sprite("ArmorSprite", cone_tex, 60.0, Vector2(2.0, -14.0), true)
		_armor_sprite.rotation = 0.08
		armor_pivot.add_child(_armor_sprite)
	elif bucket_tex != null:
		armor_pivot.position = Vector2(-4.0, -32.0)
		_armor_sprite = _make_part_sprite("ArmorSprite", bucket_tex, 58.0, Vector2(2.0, -4.0), true)
		_armor_sprite.rotation = 0.06
		armor_pivot.add_child(_armor_sprite)

	# 7. Front arm (in front of torso; cleanly detaches and hides at <2/3 HP!)
	front_arm.add_child(_make_part_sprite("FrontArmSprite", front_arm_tex, 60.0, Vector2(-24.0, 8.0), false))
	torso_pivot.move_child(front_arm, torso_pivot.get_child_count() - 1)

	return true


func _refresh_articulated_armor_texture() -> void:
	if _armor_sprite != null and is_instance_valid(_armor_sprite):
		if _armor_type == "cone" or _zombie_id == "cone_zombie":
			var cone_path: String = CONE_DAMAGED_TEX_PATH if _armor_stage >= 1 else (PARTS_DIR + "cone_hat.png")
			var ctex: Texture2D = _load_part_tex(cone_path)
			if ctex != null:
				_armor_sprite.texture = ctex
		elif _armor_type == "bucket" or _zombie_id == "bucket_zombie":
			var bkt_path: String = BUCKET_DAMAGED_TEX_PATH if _armor_stage >= 1 else (PARTS_DIR + "bucket_hat.png")
			var btex: Texture2D = _load_part_tex(bkt_path)
			if btex != null:
				_armor_sprite.texture = btex
	if _zombie_id == "wall_nut_zombie" and _head_sprite != null and is_instance_valid(_head_sprite):
		var wn_path: String = PARTS_DIR + ("wall_nut_head_cracked.png" if _armor_stage >= 1 else "wall_nut_head.png")
		var wtex: Texture2D = _load_part_tex(wn_path)
		if wtex != null:
			_head_sprite.texture = wtex


# ------------------------------------------------------------------------------
# Studio-Painted PvZ2 Zombie Sprite Builder (Fallback Single-Sprite Mode)
# ------------------------------------------------------------------------------

func _try_build_painted_zombie(zombie_id: String, armor_type: String) -> bool:
	var tex_path: String = "res://assets/art/zombies/%s.png" % zombie_id
	if not ResourceLoader.exists(tex_path):
		return false
	var loaded: Resource = ResourceLoader.load(tex_path)
	if not (loaded is Texture2D):
		return false
	var tex: Texture2D = loaded as Texture2D
	if tex.get_width() <= 0 or tex.get_height() <= 0:
		return false

	_using_painted_sprite = true

	var target_h: float = 166.0
	if zombie_id == "flag_zombie":
		target_h = 184.0
	elif zombie_id == "cone_zombie" or zombie_id == "bucket_zombie":
		target_h = 178.0
	elif zombie_id == "polevaulter_zombie":
		target_h = 174.0
	elif zombie_id == "peashooter_zombie":
		muzzle_marker.position = Vector2(-50.0, -56.0)

	var scale_f: float = target_h / float(maxi(tex.get_width(), tex.get_height()))
	_main_sprite = Sprite2D.new()
	_main_sprite.name = "MainSprite"
	_main_sprite.texture = tex
	_main_sprite.centered = true
	_main_sprite.scale = Vector2(scale_f, scale_f)
	# TorsoPivot sits at y = -34 inside BodyPivot (feet at y = 0); place bottom-aligned sprite feet cleanly on grass!
	_main_sprite.position = Vector2(0.0, 34.0 - target_h * 0.45)
	torso_pivot.add_child(_main_sprite)

	# Build crisp armor crack/dent overlays over headgear for armored & nut zombies.
	if armor_type != "none" or zombie_id == "cone_zombie" or zombie_id == "bucket_zombie" or zombie_id == "wall_nut_zombie" or zombie_id == "cherry_nut_zombie":
		armor_pivot.position = Vector2(-2.0, -48.0 if (zombie_id == "cone_zombie" or zombie_id == "bucket_zombie") else -20.0)
		_build_armor_dents(Vector2(0.0, -6.0), 18.0)

	return true


func _spawn_painted_armor_pop_off() -> void:
	if not is_inside_tree():
		return
	var debris: Node2D = Node2D.new()
	debris.name = "ArmorPopDebris"
	debris.position = Vector2(0.0, -82.0)
	rig_root.add_child(debris)
	var debris_tex_path: String = ""
	if _armor_type == "cone" or _zombie_id == "cone_zombie":
		debris_tex_path = CONE_DAMAGED_TEX_PATH
	elif _armor_type == "bucket" or _zombie_id == "bucket_zombie":
		debris_tex_path = BUCKET_DAMAGED_TEX_PATH
	if not debris_tex_path.is_empty() and ResourceLoader.exists(debris_tex_path):
		var res: Resource = ResourceLoader.load(debris_tex_path)
		if res is Texture2D:
			var sp: Sprite2D = Sprite2D.new()
			sp.texture = res as Texture2D
			var sc: float = 54.0 / float(maxi(sp.texture.get_width(), sp.texture.get_height()))
			sp.scale = Vector2(sc, sc)
			debris.add_child(sp)
	if debris.get_child_count() == 0:
		if _armor_type == "cone" or _zombie_id == "cone_zombie":
			_add_outlined_poly(debris, PackedVector2Array([
				Vector2(-20.0, 8.0), Vector2(0.0, -34.0), Vector2(20.0, 8.0),
			]), Color(0.98, 0.46, 0.10), OUTLINE_DARK, 2.8)
		elif _armor_type == "bucket" or _zombie_id == "bucket_zombie":
			_add_outlined_poly(debris, PackedVector2Array([
				Vector2(-20.0, 12.0), Vector2(-18.0, -24.0), Vector2(18.0, -24.0), Vector2(20.0, 12.0),
			]), Color(0.66, 0.72, 0.78), OUTLINE_DARK, 2.8)
		else:
			var shell_col: Color = Color(0.86, 0.18, 0.26) if _zombie_id == "cherry_nut_zombie" else Color(0.76, 0.52, 0.27)
			_add_outlined_ellipse(debris, Vector2.ZERO, 20.0, 22.0, shell_col, OUTLINE_DARK, 2.8, 14)
	_animate_pop_off_node(debris, Vector2(32.0, -56.0), 5.4)


func _spawn_painted_limb_debris(is_head: bool) -> void:
	if not is_inside_tree():
		return
	var debris: Node2D = Node2D.new()
	debris.name = "HeadPopDebris" if is_head else "ArmPopDebris"
	debris.position = Vector2(-4.0, -68.0 if is_head else -24.0)
	rig_root.add_child(debris)
	var tex_path: String = ZOMBIE_HEAD_TEX_PATH if is_head else ZOMBIE_ARM_TEX_PATH
	if ResourceLoader.exists(tex_path):
		var hres: Resource = ResourceLoader.load(tex_path)
		if hres is Texture2D:
			var sp: Sprite2D = Sprite2D.new()
			sp.texture = hres as Texture2D
			var target_sz: float = 54.0 if is_head else 48.0
			var sc: float = target_sz / float(maxi(sp.texture.get_width(), sp.texture.get_height()))
			sp.scale = Vector2(sc, sc)
			debris.add_child(sp)
	if debris.get_child_count() == 0:
		_add_outlined_ellipse(debris, Vector2.ZERO, 16.0 if is_head else 11.0, 16.0 if is_head else 7.0, SKIN_ZOMBIE, OUTLINE_DARK, 2.4, 12)
	_animate_pop_off_node(debris, Vector2(36.0, -58.0) if is_head else Vector2(22.0, -26.0), 6.2 if is_head else 3.8)


func _animate_pop_off_node(debris: Node2D, launch_offset: Vector2, spin: float) -> void:
	var init_vel: Vector2 = Vector2(launch_offset.x * 2.6, minf(launch_offset.y * 4.8, -195.0))
	_debris_entries.append({
		"node": debris,
		"vel": init_vel,
		"ang_vel": spin * 1.45,
		"ground_y": DEBRIS_GROUND_Y,
		"age": 0.0,
		"lifetime": 0.88,
	})


# ------------------------------------------------------------------------------
# Zombie Artwork Builders (All 8 Adventure 1-5 Species)
# ------------------------------------------------------------------------------

func _build_zombie_artwork(zombie_id: String, armor_type: String) -> void:
	var is_athlete: bool = (zombie_id == "polevaulter_zombie")
	var coat_col: Color = Color(0.84, 0.22, 0.20) if is_athlete else COAT_BROWN
	var coat_hi: Color = Color(0.96, 0.94, 0.90) if is_athlete else COAT_LIGHT
	var pants_col: Color = Color(0.74, 0.16, 0.16) if is_athlete else PANTS_SLATE

	# Legs (back + front with chunky shoes).
	_build_leg(back_leg, pants_col.darkened(0.16), Color(0.24, 0.16, 0.12))
	_build_leg(front_leg, pants_col, Color(0.32, 0.22, 0.16))

	# Back arm reaching left.
	_build_arm(back_arm, coat_col.darkened(0.15), SKIN_SHADE)

	# Torso coat / athletic jersey (inserted behind HeadPivot & FrontArm).
	var coat_node: Node2D = Node2D.new()
	coat_node.name = "TorsoCoat"
	torso_pivot.add_child(coat_node)
	torso_pivot.move_child(coat_node, back_arm.get_index() + 1)

	var torso_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-15.0, -44.0), Vector2(16.0, -44.0), Vector2(18.0, -6.0),
		Vector2(10.0, 4.0), Vector2(-14.0, 2.0), Vector2(-18.0, -14.0),
	])
	_add_outlined_poly(coat_node, torso_pts, coat_col, OUTLINE_DARK, 3.0)
	if is_athlete:
		# Athletic white jersey stripe.
		_add_poly(coat_node, PackedVector2Array([
			Vector2(-15.0, -28.0), Vector2(16.0, -28.0), Vector2(17.0, -18.0), Vector2(-16.0, -18.0),
		]), coat_hi)
	else:
		# Crumpled white shirt V + crooked red necktie.
		_add_outlined_poly(coat_node, PackedVector2Array([
			Vector2(-9.0, -44.0), Vector2(-2.0, -22.0), Vector2(5.0, -44.0),
		]), Color(0.93, 0.92, 0.87), OUTLINE_DARK, 2.0)
		_add_outlined_poly(coat_node, PackedVector2Array([
			Vector2(-5.0, -42.0), Vector2(-1.0, -42.0), Vector2(0.0, -14.0), Vector2(-4.0, -8.0), Vector2(-8.0, -14.0),
		]), Color(0.86, 0.14, 0.16), OUTLINE_DARK, 1.8)
		# Jacket lapel highlight.
		_add_poly(coat_node, PackedVector2Array([
			Vector2(4.0, -42.0), Vector2(14.0, -40.0), Vector2(13.0, -14.0), Vector2(6.0, -14.0),
		]), coat_hi)

	# Front arm reaching left.
	_build_arm(front_arm, coat_col, SKIN_ZOMBIE)

	# Head & Hybrid Head variants!
	match zombie_id:
		"peashooter_zombie":
			_build_peashooter_zombie_head()
		"wall_nut_zombie":
			_build_standard_zombie_head(false)
			_build_nut_armor(Color(0.76, 0.52, 0.27), Color(0.92, 0.74, 0.48), false)
		"cherry_nut_zombie":
			_build_standard_zombie_head(false)
			_build_nut_armor(Color(0.86, 0.16, 0.26), Color(1.0, 0.56, 0.58), true)
		_:
			_build_standard_zombie_head(is_athlete)

	# Standard Head Armor (Cone / Bucket) when present.
	if armor_type == "cone" or zombie_id == "cone_zombie":
		_build_cone_armor()
	elif armor_type == "bucket" or zombie_id == "bucket_zombie":
		_build_bucket_armor()

	# Props (Flag / Vaulting Pole).
	if zombie_id == "flag_zombie":
		_build_flag_prop()
	elif zombie_id == "polevaulter_zombie":
		_build_pole_prop()


func _build_leg(parent: Node2D, leg_col: Color, shoe_col: Color) -> void:
	var leg_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-6.0, 0.0), Vector2(6.0, 0.0), Vector2(5.0, 28.0), Vector2(-6.0, 28.0),
	])
	_add_outlined_poly(parent, leg_pts, leg_col, OUTLINE_DARK, 2.6)
	var shoe_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-15.0, 26.0), Vector2(7.0, 26.0), Vector2(8.0, 35.0), Vector2(-17.0, 35.0),
	])
	_add_outlined_poly(parent, shoe_pts, shoe_col, OUTLINE_DARK, 2.6)


func _build_arm(parent: Node2D, sleeve_col: Color, hand_col: Color) -> void:
	var arm_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-4.0, -5.0), Vector2(5.0, -5.0), Vector2(-24.0, 14.0), Vector2(-30.0, 7.0),
	])
	_add_outlined_poly(parent, arm_pts, sleeve_col, OUTLINE_DARK, 2.6)
	_add_outlined_ellipse(parent, Vector2(-30.0, 12.0), 7.0, 5.5, hand_col, OUTLINE_DARK, 2.2)


func _build_standard_zombie_head(is_athlete: bool) -> void:
	var head_base: Node2D = Node2D.new()
	head_base.name = "HeadVisual"
	head_pivot.add_child(head_base)
	head_pivot.move_child(head_base, 0)

	# Drooping zombie jaw + rounded cranium.
	_add_outlined_ellipse(head_base, Vector2(-4.0, -4.0), 17.0, 13.0, SKIN_SHADE, OUTLINE_DARK, 2.8)
	_add_outlined_ellipse(head_base, Vector2(0.0, -18.0), 22.0, 21.0, SKIN_ZOMBIE, OUTLINE_DARK, 3.0)
	_add_ellipse_child(head_base, Vector2(-6.0, -25.0), 10.0, 7.0, Color(0.72, 0.84, 0.66, 0.55))

	# Asymmetrical iconic PvZ2 googly eyes!
	_add_outlined_ellipse(head_base, Vector2(-12.0, -19.0), 7.6, 8.2, Color(0.98, 0.97, 0.86), OUTLINE_DARK, 2.0)
	_add_ellipse_child(head_base, Vector2(-14.0, -19.0), 2.6, 2.6, OUTLINE_DARK)
	_add_outlined_ellipse(head_base, Vector2(2.0, -18.0), 5.6, 6.2, Color(0.98, 0.97, 0.86), OUTLINE_DARK, 2.0)
	_add_ellipse_child(head_base, Vector2(0.0, -18.0), 2.2, 2.2, OUTLINE_DARK)

	# Toothy goofy mouth.
	_add_outlined_poly(head_base, PackedVector2Array([
		Vector2(-15.0, -6.0), Vector2(-2.0, -5.0), Vector2(-3.0, 3.0), Vector2(-14.0, 2.0),
	]), Color(0.24, 0.12, 0.14), OUTLINE_DARK, 2.0)
	_add_poly(head_base, PackedVector2Array([
		Vector2(-13.0, -5.0), Vector2(-9.0, -5.0), Vector2(-9.0, -1.0), Vector2(-13.0, -1.0),
	]), Color(0.96, 0.94, 0.78))
	_add_poly(head_base, PackedVector2Array([
		Vector2(-7.0, -5.0), Vector2(-4.0, -5.0), Vector2(-4.0, 0.0), Vector2(-7.0, 0.0),
	]), Color(0.96, 0.94, 0.78))

	if is_athlete:
		# Bright red sweatband + fluttering ribbon tails + wild spiky hair!
		_add_outlined_poly(head_base, PackedVector2Array([
			Vector2(-21.0, -29.0), Vector2(21.0, -29.0), Vector2(20.0, -22.0), Vector2(-21.0, -22.0),
		]), Color(0.92, 0.16, 0.16), OUTLINE_DARK, 2.2)
		_add_outlined_poly(head_base, PackedVector2Array([
			Vector2(19.0, -27.0), Vector2(36.0, -32.0), Vector2(32.0, -22.0), Vector2(18.0, -23.0),
		]), Color(0.92, 0.16, 0.16), OUTLINE_DARK, 2.0)
		_add_outlined_poly(head_base, PackedVector2Array([
			Vector2(-16.0, -32.0), Vector2(-10.0, -48.0), Vector2(-2.0, -36.0),
			Vector2(8.0, -49.0), Vector2(14.0, -36.0), Vector2(22.0, -42.0), Vector2(18.0, -30.0),
		]), Color(0.18, 0.14, 0.12), OUTLINE_DARK, 2.2)
	else:
		# Classic 3 wispy zombie hair strands.
		_add_line(head_base, PackedVector2Array([Vector2(-4.0, -38.0), Vector2(-8.0, -47.0)]), OUTLINE_DARK, 2.6)
		_add_line(head_base, PackedVector2Array([Vector2(3.0, -39.0), Vector2(7.0, -49.0)]), OUTLINE_DARK, 2.6)
		_add_line(head_base, PackedVector2Array([Vector2(11.0, -36.0), Vector2(17.0, -44.0)]), OUTLINE_DARK, 2.4)


func _build_peashooter_zombie_head() -> void:
	var head_base: Node2D = Node2D.new()
	head_base.name = "HeadVisual"
	head_pivot.add_child(head_base)
	head_pivot.move_child(head_base, 0)

	var green_head: Color = Color(0.42, 0.84, 0.22)
	var green_shade: Color = Color(0.24, 0.62, 0.14)
	_add_outlined_ellipse(head_base, Vector2(2.0, -18.0), 23.0, 21.0, green_head, OUTLINE_DARK, 3.0)
	_add_ellipse_child(head_base, Vector2(6.0, -25.0), 10.0, 6.0, Color(0.72, 0.96, 0.48, 0.65))
	# Back leaf tuft (on right side since facing left!).
	_add_outlined_poly(head_base, PackedVector2Array([
		Vector2(20.0, -24.0), Vector2(36.0, -34.0), Vector2(32.0, -18.0),
	]), green_shade, OUTLINE_DARK, 2.4)

	# Left-facing Peashooter snout!
	_pea_snout = Node2D.new()
	_pea_snout.position = Vector2(-18.0, -18.0)
	head_base.add_child(_pea_snout)
	_add_outlined_poly(_pea_snout, PackedVector2Array([
		Vector2(4.0, -9.0), Vector2(-20.0, -13.0), Vector2(-24.0, -14.0),
		Vector2(-24.0, 14.0), Vector2(-20.0, 13.0), Vector2(4.0, 9.0),
	]), green_head, OUTLINE_DARK, 2.8)
	_add_outlined_ellipse(_pea_snout, Vector2(-23.0, 0.0), 6.0, 13.5, green_shade, OUTLINE_DARK, 2.4)
	_add_ellipse_child(_pea_snout, Vector2(-24.0, 0.0), 3.6, 8.2, Color(0.08, 0.16, 0.06))

	# Menacing yellow zombie-peashooter eyes!
	_add_outlined_ellipse(head_base, Vector2(-7.0, -24.0), 6.8, 7.6, Color(1.0, 0.94, 0.36), OUTLINE_DARK, 2.0)
	_add_ellipse_child(head_base, Vector2(-9.0, -24.0), 2.8, 2.8, OUTLINE_DARK)
	_add_line(head_base, PackedVector2Array([Vector2(-15.0, -31.0), Vector2(2.0, -27.0)]), OUTLINE_DARK, 3.2)


func _build_cone_armor() -> void:
	armor_pivot.position = Vector2(2.0, -34.0)
	armor_pivot.rotation = 0.14
	var cone_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-24.0, 8.0), Vector2(-20.0, 2.0), Vector2(-3.0, -44.0),
		Vector2(5.0, -44.0), Vector2(20.0, 2.0), Vector2(24.0, 8.0),
	])
	_add_outlined_poly(armor_pivot, cone_pts, Color(0.98, 0.46, 0.10), OUTLINE_DARK, 3.0)
	# Bright reflective stripe.
	_add_poly(armor_pivot, PackedVector2Array([
		Vector2(-13.0, -16.0), Vector2(13.0, -16.0), Vector2(16.0, -6.0), Vector2(-16.0, -6.0),
	]), Color(1.0, 0.96, 0.86, 0.92))
	_build_armor_dents(Vector2(0.0, -14.0), 16.0)


func _build_bucket_armor() -> void:
	armor_pivot.position = Vector2(2.0, -28.0)
	armor_pivot.rotation = 0.10
	var bucket_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-23.0, 12.0), Vector2(-20.0, -32.0), Vector2(20.0, -32.0), Vector2(23.0, 12.0),
	])
	_add_outlined_poly(armor_pivot, bucket_pts, Color(0.66, 0.72, 0.78), OUTLINE_DARK, 3.2)
	# Metallic sheen strip & rim.
	_add_poly(armor_pivot, PackedVector2Array([
		Vector2(-12.0, -29.0), Vector2(-4.0, -29.0), Vector2(-5.0, 9.0), Vector2(-14.0, 9.0),
	]), Color(0.92, 0.96, 1.0, 0.65))
	# Classic PvZ red paint drip Easter egg!
	_add_poly(armor_pivot, PackedVector2Array([
		Vector2(4.0, -30.0), Vector2(16.0, -30.0), Vector2(17.0, -10.0), Vector2(12.0, -2.0), Vector2(8.0, -16.0), Vector2(4.0, -12.0),
	]), Color(0.84, 0.16, 0.18, 0.90))
	# Metal handle bail.
	_add_line(armor_pivot, PackedVector2Array([
		Vector2(-22.0, -14.0), Vector2(-12.0, 18.0), Vector2(12.0, 18.0), Vector2(22.0, -14.0),
	]), Color(0.42, 0.46, 0.52), 3.0)
	_build_armor_dents(Vector2(0.0, -10.0), 18.0)


func _build_nut_armor(fill_col: Color, hi_col: Color, is_cherry_nut: bool) -> void:
	armor_pivot.position = Vector2(-2.0, -13.0)
	armor_pivot.rotation = 0.0
	var nut_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-25.0, 14.0), Vector2(-28.0, -10.0), Vector2(-21.0, -30.0),
		Vector2(0.0, -36.0), Vector2(21.0, -28.0), Vector2(27.0, -6.0),
		Vector2(23.0, 15.0), Vector2(0.0, 20.0),
	])
	_add_outlined_poly(armor_pivot, nut_pts, fill_col, OUTLINE_DARK, 3.2)
	_add_ellipse_child(armor_pivot, Vector2(-8.0, -14.0), 9.0, 12.0, Color(hi_col.r, hi_col.g, hi_col.b, 0.55))
	if is_cherry_nut:
		_add_outlined_poly(armor_pivot, PackedVector2Array([
			Vector2(-2.0, -34.0), Vector2(4.0, -52.0), Vector2(12.0, -54.0), Vector2(8.0, -34.0),
		]), Color(0.30, 0.78, 0.18), OUTLINE_DARK, 2.2)
		_add_outlined_poly(armor_pivot, PackedVector2Array([
			Vector2(10.0, -50.0), Vector2(26.0, -56.0), Vector2(22.0, -44.0),
		]), Color(0.38, 0.86, 0.22), OUTLINE_DARK, 2.0)

	# Angry nut-zombie eyes facing left.
	_add_outlined_ellipse(armor_pivot, Vector2(-12.0, -8.0), 6.2, 6.8, Color(1.0, 0.96, 0.86), OUTLINE_DARK, 2.0)
	_add_ellipse_child(armor_pivot, Vector2(-14.0, -8.0), 2.4, 2.4, OUTLINE_DARK)
	_add_outlined_ellipse(armor_pivot, Vector2(2.0, -8.0), 6.2, 6.8, Color(1.0, 0.96, 0.86), OUTLINE_DARK, 2.0)
	_add_ellipse_child(armor_pivot, Vector2(0.0, -8.0), 2.4, 2.4, OUTLINE_DARK)
	_add_line(armor_pivot, PackedVector2Array([Vector2(-20.0, -18.0), Vector2(-6.0, -14.0)]), OUTLINE_DARK, 3.2)
	_add_line(armor_pivot, PackedVector2Array([Vector2(-4.0, -14.0), Vector2(10.0, -18.0)]), OUTLINE_DARK, 3.2)
	_build_armor_dents(Vector2(0.0, -6.0), 20.0)


func _build_armor_dents(center: Vector2, spread: float) -> void:
	_armor_dent_1 = Node2D.new()
	_armor_dent_1.visible = false
	armor_pivot.add_child(_armor_dent_1)
	_add_line(_armor_dent_1, PackedVector2Array([
		center + Vector2(-spread * 0.6, -spread * 0.5),
		center + Vector2(-spread * 0.1, 0.0),
		center + Vector2(-spread * 0.4, spread * 0.5),
	]), OUTLINE_DARK, 3.2)

	_armor_dent_2 = Node2D.new()
	_armor_dent_2.visible = false
	armor_pivot.add_child(_armor_dent_2)
	_add_line(_armor_dent_2, PackedVector2Array([
		center + Vector2(spread * 0.5, -spread * 0.6),
		center + Vector2(spread * 0.1, -spread * 0.1),
		center + Vector2(spread * 0.6, spread * 0.4),
	]), OUTLINE_DARK, 3.8)
	_add_line(_armor_dent_2, PackedVector2Array([
		center + Vector2(-spread * 0.2, -spread * 0.7),
		center + Vector2(spread * 0.2, spread * 0.6),
	]), OUTLINE_DARK, 3.2)


func _build_flag_prop() -> void:
	prop_pivot.position = Vector2(-28.0, -26.0)
	prop_pivot.z_index = 2
	# Tall wooden flagpole held out in front of Flag Zombie.
	_add_outlined_poly(prop_pivot, PackedVector2Array([
		Vector2(-2.5, 22.0), Vector2(2.5, 22.0), Vector2(2.5, -78.0), Vector2(-2.5, -78.0),
	]), Color(0.58, 0.36, 0.18), OUTLINE_DARK, 2.2)

	var flag_holder: Node2D = Node2D.new()
	flag_holder.position = Vector2(-2.0, -52.0)
	prop_pivot.add_child(flag_holder)
	_flag_cloth = _add_outlined_poly(flag_holder, PackedVector2Array([
		Vector2(0.0, -24.0), Vector2(-44.0, -25.0), Vector2(-36.0, -10.0), Vector2(-44.0, 5.0), Vector2(0.0, 6.0),
	]), Color(0.88, 0.12, 0.16), OUTLINE_DARK, 2.4)
	# Pale brain/skull emblem waving clearly on crimson flag!
	_add_outlined_ellipse(flag_holder, Vector2(-19.0, -9.0), 8.5, 7.2, Color(0.98, 0.80, 0.84), OUTLINE_DARK, 1.8)


func _build_pole_prop() -> void:
	prop_pivot.position = Vector2(-8.0, -22.0)
	# Long diagonal metallic vaulting pole with yellow athletic stripe.
	_add_outlined_poly(prop_pivot, PackedVector2Array([
		Vector2(-68.0, 12.0), Vector2(54.0, -10.0), Vector2(55.0, -3.0), Vector2(-67.0, 19.0),
	]), Color(0.86, 0.88, 0.92), OUTLINE_DARK, 2.4)
	_add_poly(prop_pivot, PackedVector2Array([
		Vector2(-18.0, 3.0), Vector2(4.0, -1.0), Vector2(5.0, 5.0), Vector2(-17.0, 9.0),
	]), Color(0.98, 0.80, 0.16))


func _spawn_pop_off_debris(source_node: Node2D, launch_offset: Vector2, spin: float) -> void:
	if not is_inside_tree():
		return
	var debris: Node2D = Node2D.new()
	debris.name = "PopOffDebris"
	debris.position = rig_root.to_local(source_node.global_position)
	debris.z_index = 6
	rig_root.add_child(debris)
	_copy_visual_subtree_for_debris(source_node, debris)
	if debris.get_child_count() == 0:
		debris.queue_free()
		return
	_animate_pop_off_node(debris, launch_offset, spin)


func _copy_visual_subtree_for_debris(source: Node, target_parent: Node2D) -> void:
	for child: Node in source.get_children():
		if not (child is CanvasItem):
			continue
		var ci: CanvasItem = child as CanvasItem
		if not ci.visible:
			continue
		if child is Polygon2D:
			var dup_p: Polygon2D = (child as Polygon2D).duplicate() as Polygon2D
			dup_p.use_parent_material = false
			target_parent.add_child(dup_p)
		elif child is Line2D:
			var dup_l: Line2D = (child as Line2D).duplicate() as Line2D
			dup_l.use_parent_material = false
			target_parent.add_child(dup_l)
		elif child is Sprite2D:
			var dup_s: Sprite2D = (child as Sprite2D).duplicate() as Sprite2D
			dup_s.use_parent_material = false
			target_parent.add_child(dup_s)
		elif child is Node2D:
			var src_n2d: Node2D = child as Node2D
			var group: Node2D = Node2D.new()
			group.position = src_n2d.position
			group.rotation = src_n2d.rotation
			group.scale = src_n2d.scale
			_copy_visual_subtree_for_debris(src_n2d, group)
			if group.get_child_count() > 0:
				target_parent.add_child(group)
			else:
				group.free()


func _cleanup_debris_node(debris: Node2D) -> void:
	var idx: int = _debris_entries.size() - 1
	while idx >= 0:
		if _debris_entries[idx].get("node", null) == debris:
			_debris_entries.remove_at(idx)
		idx -= 1
	if is_instance_valid(debris):
		debris.queue_free()


# ------------------------------------------------------------------------------
# Vector Helpers
# ------------------------------------------------------------------------------

func _add_outlined_ellipse(
	parent: Node2D,
	center: Vector2,
	rx: float,
	ry: float,
	fill_col: Color,
	outline_col: Color,
	outline_width: float,
	segments: int = 18
) -> Polygon2D:
	if outline_width > 0.0 and outline_col.a > 0.01:
		parent.add_child(_make_ellipse_poly(center, rx + outline_width, ry + outline_width, outline_col, segments))
	var fill: Polygon2D = _make_ellipse_poly(center, rx, ry, fill_col, segments)
	parent.add_child(fill)
	return fill


func _add_ellipse_child(parent: Node2D, center: Vector2, rx: float, ry: float, col: Color, segments: int = 14) -> Polygon2D:
	var poly: Polygon2D = _make_ellipse_poly(center, rx, ry, col, segments)
	parent.add_child(poly)
	return poly


func _make_ellipse_poly(center: Vector2, rx: float, ry: float, col: Color, segments: int = 18) -> Polygon2D:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segments)
	for i: int in range(segments):
		var ang: float = TAU * float(i) / float(segments)
		pts[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry)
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


func _add_line(parent: Node2D, pts: PackedVector2Array, col: Color, width: float) -> void:
	var line: Line2D = Line2D.new()
	line.points = pts
	line.width = width
	line.default_color = col
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.antialiased = true
	parent.add_child(line)
