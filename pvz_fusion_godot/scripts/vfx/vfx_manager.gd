class_name VfxManager
extends Node2D

## Spawns and manages one-shot GPU particle bursts, fusion flashes, explosions,
## and floating sun pop callouts at 60 FPS with zero memory leaks.

const SCENE_FUSION_BURST: String = "res://scenes/vfx/fusion_burst_vfx.tscn"
const SCENE_FUSION_CHERRY: String = "res://scenes/vfx/fusion_cherry_vfx.tscn"
const SCENE_FUSION_SUN_BOMB: String = "res://scenes/vfx/fusion_sun_bomb_vfx.tscn"
const SCENE_CHERRY_EXPLOSION: String = "res://scenes/vfx/cherry_explosion_vfx.tscn"
const SCENE_SUN_POP: String = "res://scenes/vfx/sun_pop_vfx.tscn"

# Per-instance scene cache (freed automatically with VfxManager).
var _scene_cache: Dictionary = {}


func spawn_vfx(scene_path: String, world_pos: Vector2) -> void:
	if scene_path.is_empty():
		return
	var packed: PackedScene = _load_scene(scene_path)
	if packed == null:
		return
	var inst: Node = packed.instantiate()
	if inst is Node2D:
		var node2d: Node2D = inst as Node2D
		_place_and_attach(node2d, world_pos)
	else:
		inst.queue_free()


func spawn_sun_pop(world_pos: Vector2, amount: int) -> void:
	var packed: PackedScene = _load_scene(SCENE_SUN_POP)
	var node: BurstVfx = _instantiate_burst(packed)
	if node == null:
		node = BurstVfx.new()
		node.primary_color = Color(1.0, 0.86, 0.18, 1.0)
		node.secondary_color = Color(1.0, 1.0, 0.78, 1.0)
		node.particle_count = 14
		node.burst_radius = 48.0
		node.burst_lifetime = 0.55
		node.is_floating_pop = true
		node.ring_enabled = false
	node.callout_text = "+%d" % amount
	node.callout_color = Color(1.0, 0.96, 0.35, 1.0)
	_place_and_attach(node, world_pos)


func spawn_fusion_burst(world_pos: Vector2, is_cherry: bool = false) -> void:
	var path: String = SCENE_FUSION_CHERRY if is_cherry else SCENE_FUSION_BURST
	var packed: PackedScene = _load_scene(path)
	var node: BurstVfx = _instantiate_burst(packed)
	if node == null:
		node = BurstVfx.new()
		node.primary_color = Color(1.0, 0.30, 0.24, 1.0) if is_cherry else Color(1.0, 0.86, 0.22, 1.0)
		node.secondary_color = Color(1.0, 0.96, 0.65, 1.0)
		node.particle_count = 36 if is_cherry else 28
		node.burst_radius = 155.0 if is_cherry else 115.0
		node.burst_lifetime = 0.65
		node.smoke_enabled = is_cherry
		node.callout_text = "CHERRY FUSE!" if is_cherry else "FUSED!"
	_place_and_attach(node, world_pos)


func spawn_explosion(world_pos: Vector2, radius_px: float, is_sun_bomb: bool = false) -> void:
	var path: String = SCENE_FUSION_SUN_BOMB if is_sun_bomb else SCENE_CHERRY_EXPLOSION
	var packed: PackedScene = _load_scene(path)
	var node: BurstVfx = _instantiate_burst(packed)
	if node == null:
		node = BurstVfx.new()
		node.primary_color = Color(1.0, 0.78, 0.14, 1.0) if is_sun_bomb else Color(0.96, 0.24, 0.16, 1.0)
		node.secondary_color = Color(1.0, 0.98, 0.68, 1.0)
		node.particle_count = 46
		node.burst_lifetime = 0.72
		node.smoke_enabled = true
		node.callout_text = "SOLAR BOOM!" if is_sun_bomb else "POWIE!"
	var effective_radius: float = maxf(radius_px, 90.0)
	node.configure_runtime(effective_radius)
	_place_and_attach(node, world_pos)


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
