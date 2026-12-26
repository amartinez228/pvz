class_name BurstVfx
extends Node2D

## Reusable / self-freeing GPUParticles2D + shockwave ring + comic callout VFX prefab.
## Supports shared pre-built textures & ParticleProcessMaterials + object pooling via
## VfxManager so rapid Gatling / 36-pea bursts allocate zero GPU resources on iPhone.

@export var preset_id: String = "fusion_burst"
@export var primary_color: Color = Color(1.0, 0.88, 0.24, 1.0)
@export var secondary_color: Color = Color(1.0, 0.99, 0.78, 1.0)
@export var particle_count: int = 26
@export var burst_radius: float = 120.0
@export var burst_lifetime: float = 0.55
@export var min_speed: float = 95.0
@export var max_speed: float = 260.0
@export var particle_scale_min: float = 0.45
@export var particle_scale_max: float = 1.15
@export var gravity_y: float = 180.0
@export var ring_enabled: bool = true
@export var smoke_enabled: bool = false
@export var callout_text: String = ""
@export var callout_color: Color = Color(1.0, 0.96, 0.52, 1.0)
@export var is_floating_pop: bool = false

var pool_key: String = ""
var on_finished_callback: Callable = Callable()

var _elapsed: float = 0.0
var _total_duration: float = 0.85
var _flash_alpha: float = 1.0
var _ring_progress: float = 0.0
var _callout_label: Label = null
var _particles: GPUParticles2D = null
var _smoke_particles: GPUParticles2D = null

var _shared_tex_32: Texture2D = null
var _shared_tex_48: Texture2D = null
var _shared_main_mat: ParticleProcessMaterial = null
var _shared_smoke_mat: ParticleProcessMaterial = null
var _active_mat_radius: float = -1.0
var _defaults_captured: bool = false
var _default_burst_radius: float = 120.0
var _default_min_speed: float = 95.0
var _default_max_speed: float = 260.0
var _default_callout_text: String = ""
var _default_callout_color: Color = Color(1.0, 0.96, 0.52, 1.0)


func set_shared_resources(
	tex_32: Texture2D,
	tex_48: Texture2D,
	main_mat: ParticleProcessMaterial,
	smoke_mat: ParticleProcessMaterial = null
) -> void:
	_shared_tex_32 = tex_32
	_shared_tex_48 = tex_48
	_shared_main_mat = main_mat
	_shared_smoke_mat = smoke_mat


func capture_scene_defaults() -> void:
	if not _defaults_captured:
		_defaults_captured = true
		_default_burst_radius = burst_radius
		_default_min_speed = min_speed
		_default_max_speed = max_speed
		_default_callout_text = callout_text
		_default_callout_color = callout_color


func _ready() -> void:
	capture_scene_defaults()
	z_index = 40
	_total_duration = maxf(burst_lifetime + 0.30, 0.45)
	_configure_particles()
	_sync_callout_label()
	queue_redraw()


func configure_runtime(radius_px: float, override_callout: String = "") -> void:
	capture_scene_defaults()
	if radius_px > 0.0:
		burst_radius = radius_px
		max_speed = maxf(max_speed, radius_px * 1.65)
		min_speed = maxf(min_speed, radius_px * 0.55)
	if not override_callout.is_empty():
		callout_text = override_callout
		if _callout_label != null:
			_callout_label.text = callout_text
			_callout_label.visible = true


func replay_at(world_pos: Vector2, radius_px: float = -1.0, override_callout: String = "", override_callout_color: Color = Color(-1.0, -1.0, -1.0, -1.0)) -> void:
	capture_scene_defaults()
	burst_radius = _default_burst_radius
	min_speed = _default_min_speed
	max_speed = _default_max_speed
	callout_text = _default_callout_text
	callout_color = _default_callout_color
	if radius_px > 0.0:
		configure_runtime(radius_px, override_callout)
	elif not override_callout.is_empty():
		callout_text = override_callout
	if override_callout_color.r >= 0.0:
		callout_color = override_callout_color

	if is_inside_tree():
		global_position = world_pos
	else:
		position = world_pos

	_elapsed = 0.0
	_total_duration = maxf(burst_lifetime + 0.30, 0.45)
	_flash_alpha = 1.0
	_ring_progress = 0.0
	visible = true
	set_process(true)

	if _particles == null:
		_configure_particles()
	else:
		var vis_extent: float = maxf(burst_radius * 2.5, 420.0)
		var vis_rect: Rect2 = Rect2(-vis_extent, -vis_extent, vis_extent * 2.0, vis_extent * 2.0)
		var radius_matches_default: bool = absf(burst_radius - _default_burst_radius) <= 1.0
		_particles.visibility_rect = vis_rect
		if radius_matches_default and _shared_main_mat != null:
			if _particles.process_material != _shared_main_mat:
				_particles.process_material = _shared_main_mat
				_active_mat_radius = _default_burst_radius
		elif not is_equal_approx(_active_mat_radius, burst_radius):
			_particles.process_material = build_main_material()
			_active_mat_radius = burst_radius
		_particles.restart()
		_particles.emitting = true
		if _smoke_particles != null:
			_smoke_particles.visibility_rect = vis_rect
			if radius_matches_default and _shared_smoke_mat != null:
				if _smoke_particles.process_material != _shared_smoke_mat:
					_smoke_particles.process_material = _shared_smoke_mat
			elif not radius_matches_default:
				_smoke_particles.process_material = build_smoke_material()
			_smoke_particles.restart()
			_smoke_particles.emitting = true

	_sync_callout_label()
	queue_redraw()


func _process(delta: float) -> void:
	_elapsed += delta
	var ring_dur: float = maxf(burst_lifetime * 0.78, 0.22)
	_ring_progress = clampf(_elapsed / ring_dur, 0.0, 1.0)
	_flash_alpha = clampf(1.0 - (_elapsed / maxf(burst_lifetime * 0.42, 0.14)), 0.0, 1.0)

	if _callout_label != null and _callout_label.visible:
		var pop_t: float = clampf(_elapsed / maxf(_total_duration, 0.35), 0.0, 1.0)
		var rise: float = lerpf(-18.0, -78.0 if is_floating_pop else -56.0, _ease_out_cubic(pop_t))
		_callout_label.position.y = rise - 22.0
		var scale_bounce: float = 1.0
		if pop_t < 0.22:
			scale_bounce = lerpf(0.45, 1.22, pop_t / 0.22)
		elif pop_t < 0.40:
			scale_bounce = lerpf(1.22, 1.0, (pop_t - 0.22) / 0.18)
		_callout_label.scale = Vector2(scale_bounce, scale_bounce)
		var alpha: float = 1.0
		if pop_t > 0.65:
			alpha = clampf(1.0 - (pop_t - 0.65) / 0.35, 0.0, 1.0)
		_callout_label.modulate = Color(1.0, 1.0, 1.0, alpha)

	queue_redraw()

	if _elapsed >= _total_duration:
		if on_finished_callback.is_valid():
			visible = false
			set_process(false)
			if _particles != null:
				_particles.emitting = false
			if _smoke_particles != null:
				_smoke_particles.emitting = false
			on_finished_callback.call(self)
		else:
			queue_free()


func _draw() -> void:
	if _flash_alpha > 0.01:
		var core_r: float = burst_radius * (0.28 + 0.34 * (1.0 - _flash_alpha))
		var outer_col: Color = Color(primary_color.r, primary_color.g, primary_color.b, _flash_alpha * 0.55)
		var inner_col: Color = Color(secondary_color.r, secondary_color.g, secondary_color.b, _flash_alpha * 0.85)
		draw_circle(Vector2.ZERO, core_r, outer_col)
		draw_circle(Vector2.ZERO, core_r * 0.56, inner_col)

	if ring_enabled and _ring_progress < 0.99:
		var eased: float = _ease_out_cubic(_ring_progress)
		var radius: float = lerpf(burst_radius * 0.14, burst_radius, eased)
		var alpha: float = clampf((1.0 - _ring_progress) * 0.92, 0.0, 1.0)
		var width: float = lerpf(9.0, 2.0, eased)
		var ring_col: Color = Color(primary_color.r, primary_color.g, primary_color.b, alpha)
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, ring_col, width, true)
		var inner_ring_col: Color = Color(secondary_color.r, secondary_color.g, secondary_color.b, alpha * 0.72)
		draw_arc(Vector2.ZERO, radius * 0.76, 0.0, TAU, 32, inner_ring_col, maxf(width * 0.55, 1.5), true)


func _configure_particles() -> void:
	var existing: Node = get_node_or_null("Particles")
	if existing is GPUParticles2D:
		_particles = existing as GPUParticles2D
	else:
		_particles = GPUParticles2D.new()
		_particles.name = "Particles"
		add_child(_particles)

	var vis_extent: float = maxf(burst_radius * 2.5, 420.0)
	var vis_rect: Rect2 = Rect2(-vis_extent, -vis_extent, vis_extent * 2.0, vis_extent * 2.0)

	_particles.one_shot = true
	_particles.explosiveness = 0.90 if not is_floating_pop else 0.75
	_particles.amount = maxi(particle_count, 4)
	_particles.lifetime = maxf(burst_lifetime, 0.25)
	_particles.visibility_rect = vis_rect
	_particles.texture = _shared_tex_32 if _shared_tex_32 != null else create_radial_particle_texture(32)
	var use_shared_main: bool = _shared_main_mat != null and absf(burst_radius - _default_burst_radius) <= 1.0
	_particles.process_material = _shared_main_mat if use_shared_main else build_main_material()
	_active_mat_radius = burst_radius
	_particles.emitting = true

	if smoke_enabled:
		var existing_smoke: Node = get_node_or_null("SmokeParticles")
		if existing_smoke is GPUParticles2D:
			_smoke_particles = existing_smoke as GPUParticles2D
		else:
			_smoke_particles = GPUParticles2D.new()
			_smoke_particles.name = "SmokeParticles"
			add_child(_smoke_particles)
		_smoke_particles.one_shot = true
		_smoke_particles.explosiveness = 0.88
		_smoke_particles.amount = maxi(int(particle_count / 2), 8)
		_smoke_particles.lifetime = maxf(burst_lifetime * 1.15, 0.45)
		_smoke_particles.visibility_rect = vis_rect
		_smoke_particles.texture = _shared_tex_48 if _shared_tex_48 != null else create_radial_particle_texture(48)
		var use_shared_smoke: bool = _shared_smoke_mat != null and absf(burst_radius - _default_burst_radius) <= 1.0
		_smoke_particles.process_material = _shared_smoke_mat if use_shared_smoke else build_smoke_material()
		_smoke_particles.emitting = true


func build_main_material() -> ParticleProcessMaterial:
	var mat: ParticleProcessMaterial = ParticleProcessMaterial.new()
	mat.particle_flag_disable_z = true
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = maxf(burst_radius * 0.14, 8.0)
	mat.direction = Vector3(0.0, -1.0, 0.0)
	mat.spread = 180.0 if not is_floating_pop else 65.0
	mat.initial_velocity_min = min_speed
	mat.initial_velocity_max = max_speed
	mat.gravity = Vector3(0.0, gravity_y, 0.0)
	mat.damping_min = 45.0
	mat.damping_max = 110.0
	mat.scale_min = particle_scale_min
	mat.scale_max = particle_scale_max
	mat.color_ramp = build_color_ramp(secondary_color, primary_color)
	return mat


func build_smoke_material() -> ParticleProcessMaterial:
	var smoke_mat: ParticleProcessMaterial = ParticleProcessMaterial.new()
	smoke_mat.particle_flag_disable_z = true
	smoke_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	smoke_mat.emission_sphere_radius = maxf(burst_radius * 0.24, 16.0)
	smoke_mat.direction = Vector3(0.0, -1.0, 0.0)
	smoke_mat.spread = 180.0
	smoke_mat.initial_velocity_min = min_speed * 0.45
	smoke_mat.initial_velocity_max = max_speed * 0.72
	smoke_mat.gravity = Vector3(0.0, -45.0, 0.0)
	smoke_mat.damping_min = 70.0
	smoke_mat.damping_max = 140.0
	smoke_mat.scale_min = particle_scale_max * 0.9
	smoke_mat.scale_max = particle_scale_max * 1.9
	smoke_mat.color_ramp = build_color_ramp(
		Color(primary_color.r, primary_color.g, primary_color.b, 0.72),
		Color(0.24, 0.20, 0.22, 0.55)
	)
	return smoke_mat


func _sync_callout_label() -> void:
	if callout_text.is_empty():
		if _callout_label != null:
			_callout_label.visible = false
		return
	if _callout_label == null:
		_callout_label = Label.new()
		_callout_label.name = "CalloutLabel"
		_callout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_callout_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_callout_label.custom_minimum_size = Vector2(220.0, 44.0)
		_callout_label.size = Vector2(220.0, 44.0)
		_callout_label.pivot_offset = Vector2(110.0, 22.0)
		_callout_label.add_theme_color_override("font_outline_color", Color(0.14, 0.08, 0.04, 0.95))
		_callout_label.add_theme_constant_override("outline_size", 7)
		add_child(_callout_label)
	_callout_label.text = callout_text
	_callout_label.position = Vector2(-110.0, -40.0)
	_callout_label.scale = Vector2.ONE
	_callout_label.modulate = Color.WHITE
	_callout_label.visible = true
	_callout_label.add_theme_font_size_override("font_size", 28 if not is_floating_pop else 26)
	_callout_label.add_theme_color_override("font_color", callout_color)


static func create_radial_particle_texture(tex_size: int) -> GradientTexture2D:
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.42, 0.78, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.92),
		Color(1.0, 1.0, 1.0, 0.35),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.width = tex_size
	tex.height = tex_size
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.gradient = grad
	return tex


static func build_color_ramp(start_col: Color, end_col: Color) -> GradientTexture1D:
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.32, 0.78, 1.0])
	grad.colors = PackedColorArray([
		start_col,
		end_col,
		Color(end_col.r, end_col.g, end_col.b, 0.65),
		Color(end_col.r, end_col.g, end_col.b, 0.0),
	])
	var ramp: GradientTexture1D = GradientTexture1D.new()
	ramp.gradient = grad
	return ramp


func _ease_out_cubic(t: float) -> float:
	var inv: float = 1.0 - clampf(t, 0.0, 1.0)
	return 1.0 - inv * inv * inv
