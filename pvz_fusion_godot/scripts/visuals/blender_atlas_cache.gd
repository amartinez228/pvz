class_name BlenderAtlasCache
extends RefCounted

## Lazy, per-level cached loader for Blender 5.3.1 trimmed sprite-sheet atlases
## (res://assets/spritesheets/<character_id>/animations.json + atlas_XX.png).
##
## Uses Godot 4.3 AtlasTexture.margin + filter_clip so tightly trimmed frames
## maintain an exact constant ground pivot with zero animation jitter while
## keeping peak in-level iPhone VRAM well below 64 MiB.

const SPRITESHEETS_ROOT: String = "res://assets/spritesheets/"
const META_ATLAS_CACHE: StringName = &"_pvz_blender_atlas_cache"
const META_EXISTS_CACHE: StringName = &"_pvz_blender_atlas_exists"


static func _get_cache_dict() -> Dictionary:
	if Engine.has_meta(META_ATLAS_CACHE):
		var raw: Variant = Engine.get_meta(META_ATLAS_CACHE)
		if raw is Dictionary:
			return raw as Dictionary
	var d: Dictionary = {}
	Engine.set_meta(META_ATLAS_CACHE, d)
	return d


static func _get_exists_dict() -> Dictionary:
	if Engine.has_meta(META_EXISTS_CACHE):
		var raw: Variant = Engine.get_meta(META_EXISTS_CACHE)
		if raw is Dictionary:
			return raw as Dictionary
	var d: Dictionary = {}
	Engine.set_meta(META_EXISTS_CACHE, d)
	return d


static func has_atlas(character_id: String) -> bool:
	if character_id.is_empty():
		return false
	var cache: Dictionary = _get_cache_dict()
	if cache.has(character_id):
		return true
	var exists_map: Dictionary = _get_exists_dict()
	if exists_map.has(character_id):
		return exists_map.get(character_id, false) == true
	var json_path: String = _get_json_path(character_id)
	var exists: bool = FileAccess.file_exists(json_path)
	exists_map[character_id] = exists
	return exists


static func get_character_atlas(character_id: String) -> BlenderCharacterAtlas:
	if character_id.is_empty():
		return null
	var cache: Dictionary = _get_cache_dict()
	var cached_raw: Variant = cache.get(character_id, null)
	if cached_raw is BlenderCharacterAtlas:
		return cached_raw as BlenderCharacterAtlas
	if not has_atlas(character_id):
		return null
	var loaded: BlenderCharacterAtlas = _load_character_atlas(character_id)
	if loaded != null:
		cache[character_id] = loaded
	return loaded


static func preload_for_level(level_data: LevelData, registry: Node) -> int:
	if level_data == null:
		return 0
	var active_ids: Dictionary = _collect_level_character_ids(level_data, registry)
	release_unused(active_ids)
	var loaded_count: int = 0
	var keys: Array = active_ids.keys()
	for i: int in range(keys.size()):
		var k: Variant = keys[i]
		if k is String:
			var cid: String = k
			if has_atlas(cid) and get_character_atlas(cid) != null:
				loaded_count += 1
	return loaded_count


static func release_unused(keep_ids: Dictionary) -> void:
	if not Engine.has_meta(META_ATLAS_CACHE):
		return
	var cache: Dictionary = _get_cache_dict()
	var existing_keys: Array = cache.keys()
	for i: int in range(existing_keys.size()):
		var k: Variant = existing_keys[i]
		if k is String:
			var cid: String = k
			if not keep_ids.has(cid):
				cache.erase(cid)


static func clear_cache() -> void:
	if Engine.has_meta(META_ATLAS_CACHE):
		var raw: Variant = Engine.get_meta(META_ATLAS_CACHE)
		if raw is Dictionary:
			(raw as Dictionary).clear()
		Engine.remove_meta(META_ATLAS_CACHE)
	if Engine.has_meta(META_EXISTS_CACHE):
		var raw_ex: Variant = Engine.get_meta(META_EXISTS_CACHE)
		if raw_ex is Dictionary:
			(raw_ex as Dictionary).clear()
		Engine.remove_meta(META_EXISTS_CACHE)


static func get_cached_ids() -> Array[String]:
	var out: Array[String] = []
	if not Engine.has_meta(META_ATLAS_CACHE):
		return out
	var cache: Dictionary = _get_cache_dict()
	var keys: Array = cache.keys()
	for i: int in range(keys.size()):
		var k: Variant = keys[i]
		if k is String:
			out.append(k as String)
	out.sort()
	return out


static func get_cached_estimated_astc_mib() -> float:
	if not Engine.has_meta(META_ATLAS_CACHE):
		return 0.0
	var cache: Dictionary = _get_cache_dict()
	var total: float = 0.0
	var vals: Array = cache.values()
	for i: int in range(vals.size()):
		var v: Variant = vals[i]
		if v is BlenderCharacterAtlas:
			total += (v as BlenderCharacterAtlas).estimated_astc_mib
	return total


static func _get_json_path(character_id: String) -> String:
	return "%s%s/animations.json" % [SPRITESHEETS_ROOT, character_id]


static func _collect_level_character_ids(level_data: LevelData, registry: Node) -> Dictionary:
	var keep: Dictionary = {}
	var plant_pool: Dictionary = {}

	for pid: String in level_data.unlocked_plants:
		keep[pid] = true
		plant_pool[pid] = true

	# Compute transitive fusion closure reachable with this level's unlocked base plants.
	if registry != null and registry.has_method(&"get_all_recipes"):
		var raw_recipes: Variant = registry.call(&"get_all_recipes")
		if raw_recipes is Array:
			var recipes_arr: Array = raw_recipes
			var changed: bool = true
			while changed:
				changed = false
				for i: int in range(recipes_arr.size()):
					var rec_raw: Variant = recipes_arr[i]
					if not (rec_raw is FusionRecipe):
						continue
					var rec: FusionRecipe = rec_raw as FusionRecipe
					if rec.unlock_level > level_data.level_number:
						continue
					if plant_pool.has(rec.base_plant_id) and plant_pool.has(rec.catalyst_plant_id):
						if not plant_pool.has(rec.result_plant_id):
							plant_pool[rec.result_plant_id] = true
							keep[rec.result_plant_id] = true
							changed = true

	# Collect all zombies in allowed_zombies + spawn_timeline + summon_on_death targets.
	var zombie_queue: Array[String] = []
	for zid: String in level_data.allowed_zombies:
		if not keep.has(zid):
			keep[zid] = true
			zombie_queue.append(zid)
	for w: WaveData in level_data.spawn_timeline:
		if w == null:
			continue
		for sp: SpawnEntry in w.spawns:
			if sp != null and not sp.zombie_id.is_empty() and not keep.has(sp.zombie_id):
				keep[sp.zombie_id] = true
				zombie_queue.append(sp.zombie_id)

	if registry != null and registry.has_method(&"get_zombie"):
		var q_idx: int = 0
		while q_idx < zombie_queue.size():
			var zid: String = zombie_queue[q_idx]
			q_idx += 1
			var z_raw: Variant = registry.call(&"get_zombie", zid)
			if z_raw is ZombieData:
				var zdata: ZombieData = z_raw as ZombieData
				var summon_raw: Variant = zdata.get_ability_param("summon_on_death", "zombie_id", "")
				if summon_raw is String:
					var sid: String = summon_raw
					if not sid.is_empty() and not keep.has(sid):
						keep[sid] = true
						zombie_queue.append(sid)

	return keep


static func _load_character_atlas(character_id: String) -> BlenderCharacterAtlas:
	var json_path: String = _get_json_path(character_id)
	var file: FileAccess = FileAccess.open(json_path, FileAccess.READ)
	if file == null:
		return null
	var raw_text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		push_warning("BlenderAtlasCache: invalid animations.json for '%s'." % character_id)
		return null

	var root: Dictionary = parsed as Dictionary
	var atlases_raw: Variant = root.get("atlases", [])
	if not (atlases_raw is Array):
		return null
	var atlases_arr: Array = atlases_raw
	if atlases_arr.is_empty():
		return null

	var base_dir: String = "%s%s/" % [SPRITESHEETS_ROOT, character_id]
	var page_textures: Array[Texture2D] = []
	for i: int in range(atlases_arr.size()):
		var fname: String = str(atlases_arr[i])
		var page_path: String = base_dir + fname
		var tex: Texture2D = _load_texture(page_path)
		if tex == null:
			push_warning("BlenderAtlasCache: missing atlas page '%s'." % page_path)
			return null
		page_textures.append(tex)

	var canvas_v: Vector2 = _read_vec2(root.get("canvas", [168, 168]), Vector2(168.0, 168.0))
	var pivot_v: Vector2 = _read_vec2(root.get("pivot", [canvas_v.x * 0.5, canvas_v.y * 0.85]), Vector2(canvas_v.x * 0.5, canvas_v.y * 0.85))
	var ground_v: Vector2 = _read_vec2(root.get("ground_offset", [0, 42]), Vector2(0.0, 42.0))

	var data: BlenderCharacterAtlas = BlenderCharacterAtlas.new()
	data.character_id = character_id
	data.category = str(root.get("category", "plant"))
	data.canvas = canvas_v
	data.pivot = pivot_v
	data.ground_offset = ground_v
	data.runtime_scale = _as_float(root.get("runtime_scale", 0.75), 0.75)
	data.default_action = str(root.get("default_action", "Idle"))
	data.page_textures = page_textures

	var stats_raw: Variant = root.get("stats", null)
	if stats_raw is Dictionary:
		var stats_d: Dictionary = stats_raw
		data.estimated_astc_mib = _as_float(
			stats_d.get("estimated_astc_mip_mib", _as_float(stats_d.get("uncompressed_rgba8_mib", 0.0), 0.0) * 0.333),
			0.0
		)

	var sf: SpriteFrames = SpriteFrames.new()
	if sf.has_animation(&"default"):
		sf.remove_animation(&"default")

	var actions_raw: Variant = root.get("actions", null)
	if not (actions_raw is Dictionary):
		return null
	var actions_dict: Dictionary = actions_raw
	var action_keys: Array = actions_dict.keys()

	for k_idx: int in range(action_keys.size()):
		var aname: String = str(action_keys[k_idx])
		var adata_raw: Variant = actions_dict.get(aname, null)
		if not (adata_raw is Dictionary):
			continue
		var adata: Dictionary = adata_raw
		var anim_sn: StringName = StringName(aname)
		sf.add_animation(anim_sn)
		sf.set_animation_speed(anim_sn, maxf(1.0, _as_float(adata.get("fps", 12.0), 12.0)))
		var is_loop: bool = (adata.get("loop", false) == true)
		sf.set_animation_loop(anim_sn, is_loop)

		var frames_raw: Variant = adata.get("frames", [])
		var anchor_list: Array[Dictionary] = []
		if frames_raw is Array:
			var frames_arr: Array = frames_raw
			for f_idx: int in range(frames_arr.size()):
				var finfo_raw: Variant = frames_arr[f_idx]
				if not (finfo_raw is Dictionary):
					continue
				var finfo: Dictionary = finfo_raw
				var page_idx: int = _as_int(finfo.get("page", -1), -1)
				if page_idx < 0 or page_idx >= page_textures.size():
					push_warning("BlenderAtlasCache: out-of-range page index %d for '%s:%s[%d]'." % [page_idx, character_id, aname, f_idx])
					continue
				var rect_vals: Array[float] = _read_float_quad(finfo.get("rect", [0, 0, canvas_v.x, canvas_v.y]))
				var rx: float = rect_vals[0]
				var ry: float = rect_vals[1]
				var rw: float = maxf(1.0, rect_vals[2])
				var rh: float = maxf(1.0, rect_vals[3])

				var trim_v: Vector2 = _read_vec2(finfo.get("trim_origin", [0.0, 0.0]), Vector2.ZERO)
				var margin_w: float = maxf(0.0, canvas_v.x - rw)
				var margin_h: float = maxf(0.0, canvas_v.y - rh)

				var atex: AtlasTexture = AtlasTexture.new()
				atex.atlas = page_textures[page_idx]
				atex.region = Rect2(rx, ry, rw, rh)
				atex.margin = Rect2(trim_v.x, trim_v.y, margin_w, margin_h)
				atex.filter_clip = true

				var dur: float = maxf(0.05, _as_float(finfo.get("duration", 1.0), 1.0))
				sf.add_frame(anim_sn, atex, dur)

				# Store socket anchors relative to ground pivot for zero-jitter muzzle syncing
				var rel_anchors: Dictionary = {}
				var raw_anc: Variant = finfo.get("anchors", null)
				if raw_anc is Dictionary:
					var anc_d: Dictionary = raw_anc
					var akeys: Array = anc_d.keys()
					for ai: int in range(akeys.size()):
						var ak: String = str(akeys[ai])
						var pt: Vector2 = _read_vec2(anc_d.get(ak, [pivot_v.x, pivot_v.y]), pivot_v)
						rel_anchors[ak] = pt - pivot_v
				anchor_list.append(rel_anchors)

		if sf.get_frame_count(anim_sn) == 0:
			sf.remove_animation(anim_sn)
			continue
		data.action_anchors[aname] = anchor_list

	data.sprite_frames = sf
	var def_sn: StringName = StringName(data.default_action)
	if not data.has_action(def_sn) and not data.has_action(&"Idle") and not data.has_action(&"Walk"):
		push_warning("BlenderAtlasCache: atlas '%s' contains no playable default/fallback animation." % character_id)
		return null
	return data


static func _load_texture(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var res: Resource = ResourceLoader.load(res_path)
		if res is Texture2D:
			return res as Texture2D
	if FileAccess.file_exists(res_path):
		var img: Image = Image.new()
		if img.load(res_path) == OK and img.get_width() > 0 and img.get_height() > 0:
			return ImageTexture.create_from_image(img)
	return null


static func _read_vec2(raw: Variant, fallback: Vector2) -> Vector2:
	if raw is Array:
		var arr: Array = raw
		if arr.size() >= 2:
			return Vector2(_as_float(arr[0], fallback.x), _as_float(arr[1], fallback.y))
	return fallback


static func _read_float_quad(raw: Variant) -> Array[float]:
	if raw is Array:
		var arr: Array = raw
		if arr.size() >= 4:
			return [
				_as_float(arr[0], 0.0),
				_as_float(arr[1], 0.0),
				_as_float(arr[2], 1.0),
				_as_float(arr[3], 1.0),
			]
	return [0.0, 0.0, 1.0, 1.0]


static func _as_float(v: Variant, fallback: float) -> float:
	if v is float:
		return v as float
	if v is int:
		return float(v as int)
	return fallback


static func _as_int(v: Variant, fallback: int) -> int:
	if v is int:
		return v as int
	if v is float:
		return int(v as float)
	return fallback
