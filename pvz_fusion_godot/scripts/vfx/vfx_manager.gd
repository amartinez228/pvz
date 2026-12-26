class_name VfxManager
extends Node2D

## Spawns, caches, and pools one-shot GPU particle bursts, fusion flashes, explosions,
## and floating sun pop callouts at 60 FPS with zero per-hit GPU resource churn on iOS
## and zero leaked instances at exit.

const SCENE_FUSION_BURST: String = "res://scenes/vfx/fusion_burst_vfx.tscn"
const SCENE_FUSION_CHERRY: String = "res://scenes/vfx/fusion_cherry_vfx.tscn"
const SCENE_FUSION_SUN_BOMB: String = "res://scenes/vfx/fusion_sun_bomb_vfx.tscn"
const SCENE_CHERRY_EXPLOSION: String = "res://scenes/vfx/cherry_explosion_vfx.tscn"
const SCENE_SUN_POP: String = "res://scenes/vfx/sun_pop_vfx.tscn"
const SCENE_PEA_SPLAT: String = "res://scenes/vfx/pea_splat_vfx.tscn"
const SCENE_SUN_SPLAT: String = "res://scenes/vfx/sun_splat_vfx.tscn"
const SCENE_CHERRY_SPLAT: String = "res://scenes/vfx/cherry_splat_vfx.tscn"
const SCENE_NUT_SPLAT: String = "res://scenes/vfx/nut_splat_vfx.tscn"
const SCENE_POTATO_SPLAT: String = "res://scenes/vfx/potato_splat_vfx.tscn"

const MAX_POOL_PER_KEY: int = 16

const PREWARM_SCENES: PackedStringArray = [
	SCENE_PEA_SPLAT,
	SCENE_SUN_SPLAT,
	SCENE_CHERRY_SPLAT,
	SCENE_NUT_SPLAT,
	SCENE_POTATO_SPLAT,
	SCENE_SUN_POP,
	SCENE_FUSION_BURST,
	SCENE_CHERRY_EXPLOSION,
]

# Per-instance resource caches and node pools (automatically freed with VfxManager).
var _scene_cache: Dictionary = {}
var _main_material_cache: Dictionary = {}
var _smoke_material_cache: Dictionary = {}
var _pools: Dictionary = {}
var _radial_tex_32: GradientTexture2D = null
var _radial_tex_48: GradientTexture2D = null
var _pool_reuse_count: int = 0
var _prewarmed: bool = false


func _ready() -> void:
	_ensure_shared_textures()


func prewarm_common_presets() -> void:
	if _prewarmed:
		return
	_prewarmed = true
	_ensure_shared_textures()
	for scene_path: String in PREWARM_SCENES:
		var packed: PackedScene = _load_scene(scene_path)
		if packed == null:
			continue
		var burst: BurstVfx = _instantiate_burst(packed)
		if burst == null:
			continue
		_ensure_materials_for_burst(burst)
		burst.free()


func get_pool_reuse_count() -> int:
	return _pool_reuse_count


func get_cached_material_count() -> int:
	return _main_material_cache.size()


func spawn_vfx(scene_path: String, world_pos: Vector2) -> void:
	if scene_path.is_empty():
		return
	var pooled: BurstVfx = _pop_pooled_burst(scene_path)
	if pooled != null:
		pooled.replay_at(world_pos)
		return
	var packed: PackedScene = _load_scene(scene_path)
	if packed == null:
		return
	var inst: Node = packed.instantiate()
	if inst is BurstVfx:
		var burst: BurstVfx = inst as BurstVfx
		_prepare_new_burst(burst, scene_path)
		_place_and_attach(burst, world_pos)
	elif inst is Node2D:
		_place_and_attach(inst as Node2D, world_pos)
	else:
		inst.queue_free()


func spawn_sun_pop(world_pos: Vector2, amount: int) -> void:
	var callout: String = "+%d" % amount
	var col: Color = Color(1.0, 0.96, 0.35, 1.0)
	var pooled: BurstVfx = _pop_pooled_burst(SCENE_SUN_POP)
	if pooled != null:
		pooled.replay_at(world_pos, -1.0, callout, col)
		return
	var packed: PackedScene = _load_scene(SCENE_SUN_POP)
	var node: BurstVfx = _instantiate_burst(packed)
	if node == null:
		node = BurstVfx.new()
		node.preset_id = "sun_pop"
		node.primary_color = Color(1.0, 0.86, 0.18, 1.0)
		node.secondary_color = Color(1.0, 1.0, 0.78, 1.0)
		node.particle_count = 14
		node.burst_radius = 48.0
		node.burst_lifetime = 0.55
		node.is_floating_pop = true
		node.ring_enabled = false
	node.callout_text = callout
	node.callout_color = col
	_prepare_new_burst(node, SCENE_SUN_POP)
	_place_and_attach(node, world_pos)


func spawn_fusion_burst(world_pos: Vector2, is_cherry: bool = false) -> void:
	var path: String = SCENE_FUSION_CHERRY if is_cherry else SCENE_FUSION_BURST
	var pooled: BurstVfx = _pop_pooled_burst(path)
	if pooled != null:
		pooled.replay_at(world_pos)
		return
	var packed: PackedScene = _load_scene(path)
	var node: BurstVfx = _instantiate_burst(packed)
	if node == null:
		node = BurstVfx.new()
		node.preset_id = "fusion_cherry" if is_cherry else "fusion_burst"
		node.primary_color = Color(1.0, 0.30, 0.24, 1.0) if is_cherry else Color(1.0, 0.86, 0.22, 1.0)
		node.secondary_color = Color(1.0, 0.96, 0.65, 1.0)
		node.particle_count = 36 if is_cherry else 28
		node.burst_radius = 155.0 if is_cherry else 115.0
		node.burst_lifetime = 0.65
		node.smoke_enabled = is_cherry
		node.callout_text = "CHERRY FUSE!" if is_cherry else "FUSED!"
	_prepare_new_burst(node, path)
	_place_and_attach(node, world_pos)


func spawn_explosion(world_pos: Vector2, radius_px: float, is_sun_bomb: bool = false) -> void:
	var path: String = SCENE_FUSION_SUN_BOMB if is_sun_bomb else SCENE_CHERRY_EXPLOSION
	var effective_radius: float = maxf(radius_px, 90.0)
	var pooled: BurstVfx = _pop_pooled_burst(path)
	if pooled != null:
		pooled.replay_at(world_pos, effective_radius)
		return
	var packed: PackedScene = _load_scene(path)
	var node: BurstVfx = _instantiate_burst(packed)
	if node == null:
		node = BurstVfx.new()
		node.preset_id = "fusion_sun_bomb" if is_sun_bomb else "cherry_explosion"
		node.primary_color = Color(1.0, 0.78, 0.14, 1.0) if is_sun_bomb else Color(0.96, 0.24, 0.16, 1.0)
		node.secondary_color = Color(1.0, 0.98, 0.68, 1.0)
		node.particle_count = 46
		node.burst_lifetime = 0.72
		node.smoke_enabled = true
		node.callout_text = "SOLAR BOOM!" if is_sun_bomb else "POWIE!"
	_prepare_new_burst(node, path)
	node.configure_runtime(effective_radius)
	_place_and_attach(node, world_pos)


func _ensure_shared_textures() -> void:
	if _radial_tex_32 == null:
		_radial_tex_32 = BurstVfx.create_radial_particle_texture(32)
	if _radial_tex_48 == null:
		_radial_tex_48 = BurstVfx.create_radial_particle_texture(48)


func _ensure_materials_for_burst(burst: BurstVfx) -> void:
	_ensure_shared_textures()
	var mat_key: String = "%s|%.1f|%.1f|%.1f|%.1f|%s" % [
		burst.preset_id,
		burst.burst_radius,
		burst.min_speed,
		burst.max_speed,
		burst.gravity_y,
		str(burst.is_floating_pop),
	]
	if not _main_material_cache.has(mat_key):
		_main_material_cache[mat_key] = burst.build_main_material()
	if burst.smoke_enabled and not _smoke_material_cache.has(mat_key):
		_smoke_material_cache[mat_key] = burst.build_smoke_material()


func _prepare_new_burst(burst: BurstVfx, key: String) -> void:
	burst.capture_scene_defaults()
	_ensure_materials_for_burst(burst)
	var mat_key: String = "%s|%.1f|%.1f|%.1f|%.1f|%s" % [
		burst.preset_id,
		burst.burst_radius,
		burst.min_speed,
		burst.max_speed,
		burst.gravity_y,
		str(burst.is_floating_pop),
	]
	var main_mat: ParticleProcessMaterial = _main_material_cache.get(mat_key, null) as ParticleProcessMaterial
	var smoke_mat: ParticleProcessMaterial = _smoke_material_cache.get(mat_key, null) as ParticleProcessMaterial
	burst.set_shared_resources(_radial_tex_32, _radial_tex_48, main_mat, smoke_mat)
	burst.pool_key = key
	burst.on_finished_callback = Callable(self, &"_on_burst_finished")


func _pop_pooled_burst(key: String) -> BurstVfx:
	if not _pools.has(key):
		return null
	var raw_arr: Variant = _pools.get(key, null)
	if not (raw_arr is Array):
		return null
	var bucket: Array = raw_arr as Array
	while not bucket.is_empty():
		var item: Variant = bucket.pop_back()
		if item is BurstVfx and is_instance_valid(item as BurstVfx):
			_pool_reuse_count += 1
			return item as BurstVfx
	return null


func _on_burst_finished(burst: BurstVfx) -> void:
	if burst == null or not is_instance_valid(burst):
		return
	var key: String = burst.pool_key
	if key.is_empty():
		burst.queue_free()
		return
	if not _pools.has(key):
		_pools[key] = []
	var bucket: Array = _pools[key] as Array
	if bucket.size() >= MAX_POOL_PER_KEY:
		burst.queue_free()
		return
	bucket.append(burst)


func _load_scene(scene_path: String) -> PackedScene:
	if _scene_cache.has(scene_path):
		var cached: Variant = _scene_cache.get(scene_path, null)
		if cached is PackedScene:
			return cached as PackedScene
	if not ResourceLoader.exists(scene_path):
		return null
	var loaded: Resource = ResourceLoader.load(scene_path)
	if loaded is PackedScene:
		var packed: PackedScene = loaded as PackedScene
		_scene_cache[scene_path] = packed
		return packed
	return null


func _instantiate_burst(packed: PackedScene) -> BurstVfx:
	if packed == null:
		return null
	var inst: Node = packed.instantiate()
	if inst is BurstVfx:
		return inst as BurstVfx
	inst.queue_free()
	return null


func _place_and_attach(node: Node2D, world_pos: Vector2) -> void:
	add_child(node)
	if is_inside_tree():
		node.global_position = world_pos
	else:
		node.position = world_pos
