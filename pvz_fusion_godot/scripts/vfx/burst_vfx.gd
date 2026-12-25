class_name BurstVfx
extends Node2D

## Self-freeing GPUParticles2D + shockwave ring + comic callout VFX prefab script.
## Used by all res://scenes/vfx/*.tscn scenes referenced in game_data.json.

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

var _elapsed: float = 0.0
var _total_duration: float = 0.85
var _flash_alpha: float = 1.0
var _ring_progress: float = 0.0
var _callout_label: Label = null
var _particles: GPUParticles2D = null
var _smoke_particles: GPUParticles2D = null


func _ready() -> void:
	z_index = 40
	_total_duration = maxf(burst_lifetime + 0.30, 0.45)
	_configure_particles()
	if not callout_text.is_empty():
		_build_callout_label()
	queue_redraw()


func configure_runtime(radius_px: float, override_callout: String = "") -> void:
	if radius_px > 0.0:
		burst_radius = radius_px
		max_speed = maxf(max_speed, radius_px * 1.65)
		min_speed = maxf(min_speed, radius_px * 0.55)
	if not override_callout.is_empty():
		callout_text = override_callout
		if _callout_label != null:
			_callout_label.text = callout_text


func _process(delta: float) -> void:
	_elapsed += delta
	var ring_dur: float = maxf(burst_lifetime * 0.78, 0.22)
	_ring_progress = clampf(_elapsed / ring_dur, 0.0, 1.0)
	_flash_alpha = clampf(1.0 - (_elapsed / maxf(burst_lifetime * 0.42, 0.14)), 0.0, 1.0)

	if _callout_label != null:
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
	_particles.texture = _create_radial_particle_texture(32)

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
	mat.color_ramp = _build_color_ramp(secondary_color, primary_color)
	_particles.process_material = mat
	_particles.emitting = true

	if smoke_enabled:
		_smoke_particles = GPUParticles2D.new()
		_smoke_particles.name = "SmokeParticles"
		_smoke_particles.one_shot = true
		_smoke_particles.explosiveness = 0.88
		_smoke_particles.amount = maxi(int(particle_count / 2), 8)
		_smoke_particles.lifetime = maxf(burst_lifetime * 1.15, 0.45)
		_smoke_particles.visibility_rect = vis_rect
		_smoke_particles.texture = _create_radial_particle_texture(48)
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
		smoke_mat.color_ramp = _build_color_ramp(
			Color(primary_color.r, primary_color.g, primary_color.b, 0.72),
			Color(0.24, 0.20, 0.22, 0.55)
		)
		_smoke_particles.process_material = smoke_mat
		add_child(_smoke_particles)
		_smoke_particles.emitting = true


func _build_callout_label() -> void:
	_callout_label = Label.new()
	_callout_label.name = "CalloutLabel"
	_callout_label.text = callout_text
	_callout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_callout_label.custom_minimum_size = Vector2(220.0, 44.0)
	_callout_label.size = Vector2(220.0, 44.0)
	_callout_label.position = Vector2(-110.0, -40.0)
	_callout_label.pivot_offset = Vector2(110.0, 22.0)
	_callout_label.add_theme_font_size_override("font_size", 28 if not is_floating_pop else 26)
	_callout_label.add_theme_color_override("font_color", callout_color)
	_callout_label.add_theme_color_override("font_outline_color", Color(0.14, 0.08, 0.04, 0.95))
	_callout_label.add_theme_constant_override("outline_size", 7)
	add_child(_callout_label)


func _create_radial_particle_texture(tex_size: int) -> GradientTexture2D:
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


func _build_color_ramp(start_col: Color, end_col: Color) -> GradientTexture1D:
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
