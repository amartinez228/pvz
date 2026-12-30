extends SceneTree

## Headless verification suite for Phase 3 visuals, shaders, cutout rigs,
## procedural icons, lawn highlights, GPU particle VFX scenes, and procedural SFX.

const EXPECTED_PLANTS: PackedStringArray = [
	"peashooter", "sunflower", "wall_nut", "potato_mine", "cherry_bomb", "chomper",
	"pea_sunflower", "pea_nut", "cherry_shooter", "cherry_nut", "potato_nut",
	"sun_nut", "sun_bomb", "pea_mine", "sun_mine", "cherry_mine", "super_cherry_shooter",
	"double_shooter", "twin_sunflower", "big_wall_nut", "gatling_pea",
	"double_cherry", "cherry_gatling", "super_sun_nut", "twin_sun_pea", "cherry_pea_nut",
	"obsidian_wall_nut", "split_pea", "cherry_split", "ultimate_gatling", "ultimate_sun_nut",
	"pea_chomper", "nut_chomper", "super_chomper", "sun_chomper",
	"potato_chomper", "cherry_chomper", "ultimate_chomper",
]

const EXPECTED_ZOMBIES: PackedStringArray = [
	"normal_zombie", "flag_zombie", "cone_zombie", "bucket_zombie",
	"polevaulter_zombie", "peashooter_zombie", "wall_nut_zombie", "cherry_nut_zombie",
	"cherry_shooter_zombie", "bucket_nut_zombie", "sun_nut_zombie",
	"door_zombie", "cherry_paper_zombie", "bucket_polevaulter_zombie", "iron_pea_zombie",
]

const EXPECTED_PROJECTILES: PackedStringArray = [
	"pea", "small_sun_pea", "cherry_pea", "rolling_nut", "rolling_cherry_nut",
	"potato_pea", "super_cherry_bomb", "zombie_pea", "zombie_cherry_pea",
	"chomper_pea", "super_chomp_bolt", "iron_zombie_pea",
]

const EXPECTED_BLENDER_RIGS: PackedStringArray = [
	"peashooter", "sunflower", "wall_nut", "potato_mine", "cherry_bomb", "chomper",
	"pea_sunflower", "cherry_shooter", "cherry_gatling", "pea_nut", "cherry_nut",
	"sun_nut", "super_sun_nut", "potato_nut", "pea_mine", "twin_sun_pea",
	"cherry_pea_nut", "obsidian_wall_nut",
	"split_pea", "cherry_split", "ultimate_gatling", "ultimate_sun_nut",
	"sun_bomb", "sun_mine", "cherry_mine", "twin_sunflower", "big_wall_nut",
	"double_shooter", "gatling_pea", "double_cherry", "super_cherry_shooter",
	"pea_chomper", "nut_chomper", "super_chomper", "sun_chomper",
	"potato_chomper", "cherry_chomper", "ultimate_chomper",
	"normal_zombie", "flag_zombie", "cone_zombie", "bucket_zombie",
	"polevaulter_zombie", "bucket_polevaulter_zombie",
	"peashooter_zombie", "cherry_shooter_zombie", "wall_nut_zombie",
	"cherry_nut_zombie", "bucket_nut_zombie", "sun_nut_zombie",
	"door_zombie", "cherry_paper_zombie", "iron_pea_zombie",
]

const EXPECTED_VFX_SCENES: PackedStringArray = [
	"res://scenes/vfx/fusion_burst_vfx.tscn",
	"res://scenes/vfx/fusion_cherry_vfx.tscn",
	"res://scenes/vfx/fusion_sun_bomb_vfx.tscn",
	"res://scenes/vfx/cherry_explosion_vfx.tscn",
	"res://scenes/vfx/pea_splat_vfx.tscn",
	"res://scenes/vfx/sun_splat_vfx.tscn",
	"res://scenes/vfx/cherry_splat_vfx.tscn",
	"res://scenes/vfx/nut_splat_vfx.tscn",
	"res://scenes/vfx/potato_splat_vfx.tscn",
	"res://scenes/vfx/sun_pop_vfx.tscn",
]


func _initialize() -> void:
	var failures: Array[String] = []
	print("=== PvZ Fusion Phase 3 Visuals Validation ===")

	var root_holder: Node2D = Node2D.new()
	root_holder.name = "VisualsTestRoot"
	root.add_child(root_holder)

	_test_shaders(failures)
	_test_blender_atlas_cache(failures)
	_test_plant_rigs(root_holder, failures)
	_test_zombie_rigs(root_holder, failures)
	_test_projectile_sun_mower(root_holder, failures)
	_test_lawn_visuals(root_holder, failures)
	_test_procedural_icons(failures)
	_test_vfx_scenes_and_manager(root_holder, failures)
	_test_sfx_synthesizer(root_holder, failures)

	# Clean up all scene nodes immediately so exit reports 0 leaked instances.
	for child: Node in root_holder.get_children():
		child.free()
	root_holder.free()
	ProceduralIconFactory.clear_cache()
	BlenderAtlasCache.clear_cache()

	if failures.is_empty():
		print("=== ALL PHASE 3 VISUALS VALIDATION CHECKS PASSED ===")
		quit(0)
	else:
		for msg: String in failures:
			push_error("[FAIL] " + msg)
		quit(1)


func _test_shaders(failures: Array[String]) -> void:
	var hit_res: Resource = ResourceLoader.load("res://assets/shaders/hit_flash.gdshader")
	var aura_res: Resource = ResourceLoader.load("res://assets/shaders/fusion_aura.gdshader")
	if not (hit_res is Shader):
		failures.append("hit_flash.gdshader failed to load as Shader.")
	else:
		var hit_code: String = (hit_res as Shader).code
		if not hit_code.contains("_Brightness") or not hit_code.contains("_FlashMix"):
			failures.append("hit_flash.gdshader missing _Brightness or _FlashMix uniform.")
	if not (aura_res is Shader):
		failures.append("fusion_aura.gdshader failed to load as Shader.")
	else:
		var aura_code: String = (aura_res as Shader).code
		if aura_code.contains("pow("):
			failures.append("fusion_aura.gdshader must not call pow() (undefined for negative bases on Metal/Vulkan).")
		if aura_code.contains("smoothstep(1.0,"):
			failures.append("fusion_aura.gdshader must not use reversed smoothstep(1.0, ...) edges.")
		if not aura_code.contains("dist > 0.0001"):
			failures.append("fusion_aura.gdshader must guard atan(0.0, 0.0) when dist == 0.")
		var aura_mat: ShaderMaterial = ShaderMaterial.new()
		aura_mat.shader = aura_res as Shader
		aura_mat.set_shader_parameter(&"_Mode", 0)
		aura_mat.set_shader_parameter(&"_Intensity", 1.25)
	print("[PASS] Shaders loaded & Vulkan/Metal GLSL safety verified.")


func _test_blender_atlas_cache(failures: Array[String]) -> void:
	BlenderAtlasCache.clear_cache()
	for cid: String in EXPECTED_BLENDER_RIGS:
		if not BlenderAtlasCache.has_atlas(cid):
			failures.append("Missing synced Blender spritesheet animations.json for '%s'." % cid)
			continue
		var adata: BlenderCharacterAtlas = BlenderAtlasCache.get_character_atlas(cid)
		if adata == null or adata.sprite_frames == null:
			failures.append("BlenderAtlasCache failed to load SpriteFrames for '%s'." % cid)
			continue
		var def_sn: StringName = StringName(adata.default_action)
		if not adata.has_action(def_sn):
			failures.append("Blender atlas '%s' missing default_action '%s'." % [cid, adata.default_action])
			continue
		var frame_tex: Texture2D = adata.sprite_frames.get_frame_texture(def_sn, 0)
		if not (frame_tex is AtlasTexture):
			failures.append("Blender atlas '%s' frame 0 must be AtlasTexture." % cid)
		else:
			var atex: AtlasTexture = frame_tex as AtlasTexture
			if not atex.filter_clip:
				failures.append("Blender atlas '%s' AtlasTexture must enable filter_clip=true." % cid)
			if atex.region.size.x <= 0.0 or atex.region.size.y <= 0.0:
				failures.append("Blender atlas '%s' invalid region size." % cid)
			var virtual_size: Vector2 = atex.region.size + atex.margin.size
			if absf(virtual_size.x - adata.canvas.x) > 1.5 or absf(virtual_size.y - adata.canvas.y) > 1.5:
				failures.append("Blender atlas '%s' margin+region (%s) does not reconstruct canvas (%s)." % [cid, str(virtual_size), str(adata.canvas)])

	var total_astc_mib: float = BlenderAtlasCache.get_cached_estimated_astc_mib()
	if total_astc_mib <= 0.0:
		failures.append("BlenderAtlasCache estimated ASTC VRAM must be positive (got %.2f MiB)." % total_astc_mib)

	# Verify peak per-level preloaded VRAM budget (< 64 MiB on iPhone) using heaviest unlocked Level 8!
	var reg_script: GDScript = load("res://scripts/autoload/fusion_registry.gd") as GDScript
	if reg_script != null:
		var tmp_reg: Node = reg_script.new() as Node
		if tmp_reg != null:
			tmp_reg.call(&"load_from_json", "res://data/game_data.json")
			var lv8: LevelData = tmp_reg.call(&"get_level", 8) as LevelData
			if lv8 != null:
				BlenderAtlasCache.preload_for_level(lv8, tmp_reg)
				var peak_lv8_mib: float = BlenderAtlasCache.get_cached_estimated_astc_mib()
				if peak_lv8_mib <= 0.0 or peak_lv8_mib >= 64.0:
					failures.append("Level 8 preloaded ASTC VRAM exceeded 64 MiB iPhone budget (got %.2f MiB)." % peak_lv8_mib)
				print("[PASS] Level 8 per-level preloaded VRAM: %.2f MiB ASTC (< 64 MiB iPhone budget)." % peak_lv8_mib)
			tmp_reg.free()

	# Verify release_unused evicts non-level characters cleanly
	BlenderAtlasCache.release_unused({"peashooter": true, "normal_zombie": true})
	var kept_ids: Array[String] = BlenderAtlasCache.get_cached_ids()
	if kept_ids.size() != 2:
		failures.append("BlenderAtlasCache.release_unused must retain only keep_ids (expected 2, got %d)." % kept_ids.size())
	print("[PASS] BlenderAtlasCache verified all %d trimmed atlases (%.2f MiB full roster ASTC) + eviction." % [EXPECTED_BLENDER_RIGS.size(), total_astc_mib])


func _test_plant_rigs(holder: Node2D, failures: Array[String]) -> void:
	var load_res: DataValidationResult = GameDataLoader.load_from_json_file("res://data/game_data.json")
	if not load_res.is_valid():
		failures.append("Could not load game_data.json for PlantRig test.")
		return
	var by_id: Dictionary = {}
	for p: PlantData in load_res.catalog.plants:
		by_id[p.id] = p

	for pid: String in EXPECTED_PLANTS:
		var raw: Variant = by_id.get(pid, null)
		if not (raw is PlantData):
			failures.append("Missing PlantData '%s' in game_data.json." % pid)
			continue
		var pd: PlantData = raw as PlantData
		var rig: PlantRig = PlantRig.new()
		holder.add_child(rig)
		rig.setup(pd)
		rig.play_plant_pop()
		rig.play_produce_sun()
		rig.play_shoot(pd.attack_rate)
		rig.play_muzzle_flash()
		rig.play_hit_flash()
		rig.play_fusion_birth()
		rig.set_damage_stage(1)
		rig.set_damage_stage(2)
		rig.set_damage_stage(0)
		rig.set_armed(false)
		rig.set_armed(true)
		rig.play_fuse_swell(0.5)
		if pd.has_behavior("chomp_devour"):
			rig.play_chomp_bite()
			rig.set_chewing(true)
			rig.set_chewing(false)
			rig.play_chomp_swallow()
		rig.set_iron_armor(true)
		rig.set_iron_armor(false)
		rig.play_plant_food_burst()
		rig.set_ghost_mode(true, Color(1.0, 0.92, 0.35, 0.65))
		rig.set_ghost_mode(false)
		rig._process(0.05)
		if rig.body_pivot == null or rig.body_pivot.material == null:
			failures.append("PlantRig '%s' missing per-entity ShaderMaterial." % pid)
		if pid in [
			"peashooter", "sunflower", "pea_sunflower", "cherry_shooter", "super_cherry_shooter",
			"double_shooter", "gatling_pea", "double_cherry", "cherry_gatling",
		]:
			if not rig.is_blender_atlas() and (not rig.is_articulated_puppet() or rig.base_leaves.get_child_count() == 0 or rig.stem_node.get_child_count() == 0):
				failures.append("PlantRig '%s' must build as either a Blender atlas or articulated multi-part puppet." % pid)
		if EXPECTED_BLENDER_RIGS.has(pid) and not rig.is_blender_atlas():
			failures.append("PlantRig '%s' must render via synced Blender 5.3 SpriteFrames atlas." % pid)
		rig.free()

	# Verify exact Phase 0 hit-flash decay curve & per-entity material isolation!
	var rig_a: PlantRig = PlantRig.new()
	var rig_b: PlantRig = PlantRig.new()
	holder.add_child(rig_a)
	holder.add_child(rig_b)
	rig_a.setup(by_id["peashooter"] as PlantData)
	rig_b.setup(by_id["sunflower"] as PlantData)
	rig_a.play_hit_flash()
	var mat_a: ShaderMaterial = rig_a.body_pivot.material as ShaderMaterial
	var mat_b: ShaderMaterial = rig_b.body_pivot.material as ShaderMaterial
	if mat_a == mat_b:
		failures.append("PlantRig instances must NOT share the same ShaderMaterial.")
	var b_start: float = _as_float(mat_a.get_shader_parameter(&"_Brightness"))
	var b_other: float = _as_float(mat_b.get_shader_parameter(&"_Brightness"))
	if absf(b_start - 4.0) > 0.01 or absf(b_other - 1.0) > 0.01:
		failures.append("Hit-flash isolation/peak failed: A=%.2f B=%.2f" % [b_start, b_other])
	rig_a._process(0.10)
	var b_mid: float = _as_float(mat_a.get_shader_parameter(&"_Brightness"))
	if absf(b_mid - 2.5) > 0.02:
		failures.append("Hit-flash mid-decay mismatch at t=0.10s: expected 2.50, got %.2f" % b_mid)
	rig_a._process(0.12)
	var b_end: float = _as_float(mat_a.get_shader_parameter(&"_Brightness"))
	if absf(b_end - 1.0) > 0.01:
		failures.append("Hit-flash end-decay mismatch after 0.22s: expected 1.00, got %.2f" % b_end)
	rig_a.set_ghost_mode(true, Color(1.0, 0.92, 0.35, 0.65))
	rig_a.shadow_node.modulate = Color(1.0, 1.0, 1.0, 0.0)
	rig_a.setup(by_id["peashooter"] as PlantData)
	if not rig_a.shadow_node.visible or absf(rig_a.shadow_node.modulate.a - 1.0) > 0.01:
		failures.append("PlantRig.setup() did not reset ghost mode or shadow_node.modulate.")
	rig_a.free()
	rig_b.free()

	# Also verify unknown plant fallback doesn't crash.
	var fallback_data: PlantData = PlantData.new()
	fallback_data.id = "future_plasma_pea"
	fallback_data.is_hybrid = true
	var fallback_rig: PlantRig = PlantRig.new()
	holder.add_child(fallback_rig)
	fallback_rig.setup(fallback_data)
	fallback_rig._process(0.05)
	fallback_rig.free()
	print("[PASS] PlantRig verified across all %d plants + fallback." % EXPECTED_PLANTS.size())


func _test_zombie_rigs(holder: Node2D, failures: Array[String]) -> void:
	var load_res: DataValidationResult = GameDataLoader.load_from_json_file("res://data/game_data.json")
	if not load_res.is_valid():
		failures.append("Could not load game_data.json for ZombieRig test.")
		return
	var by_id: Dictionary = {}
	for z: ZombieData in load_res.catalog.zombies:
		by_id[z.id] = z

	for zid: String in EXPECTED_ZOMBIES:
		var raw: Variant = by_id.get(zid, null)
		if not (raw is ZombieData):
			failures.append("Missing ZombieData '%s' in game_data.json." % zid)
			continue
		var zd: ZombieData = raw as ZombieData
		var rig: ZombieRig = ZombieRig.new()
		holder.add_child(rig)
		rig.setup(zd)
		rig.set_walking(true, 1.2)
		rig._process(0.05)
		rig.set_eating(true)
		rig.play_bite_lunge()
		rig._process(0.05)
		rig.play_shoot()
		rig.play_hit_flash()
		rig.set_plant_food_glow(true)
		rig._process(0.05)
		rig.set_plant_food_glow(false)
		rig.set_armor_stage(1, false)
		rig.set_armor_stage(2, true)
		rig.set_limb_stage(1)
		if EXPECTED_BLENDER_RIGS.has(zid) and not rig.is_blender_atlas():
			failures.append("ZombieRig '%s' must render via synced Blender 5.3 SpriteFrames atlas." % zid)
		if not rig.is_blender_atlas():
			if rig.is_articulated_puppet() and rig.front_arm.visible:
				failures.append("ZombieRig '%s' must hide front_arm on limb_stage 1 (<2/3 HP)." % zid)
			rig.set_limb_stage(2)
			if rig.is_articulated_puppet() and rig.head_pivot.visible:
				failures.append("ZombieRig '%s' must hide head_pivot on limb_stage 2 (<1/3 HP)." % zid)
			if not rig.is_articulated_puppet():
				failures.append("ZombieRig '%s' must build as an articulated multi-part puppet." % zid)
		else:
			rig.set_limb_stage(2)
		if zid == "polevaulter_zombie":
			rig.play_vault(0.6)
		rig.play_death(zid == "normal_zombie")
		if zid == "normal_zombie":
			if not rig.head_pivot.visible or rig.head_pivot.get_node_or_null("AshCartoonEyes") == null:
				failures.append("Ash-burned ZombieRig must restore silhouette head and spawn AshCartoonEyes even after lethal limb_stage 2.")
			rig._process(0.12)
			# Parabolic debris spawned during limb drop must advance and clean up cleanly.
			rig._process(1.0)
			if rig.get_active_debris_count() != 0:
				failures.append("ZombieRig parabolic debris must clean up after lifetime expires.")
		rig._process(0.05)
		if rig.body_pivot == null or rig.body_pivot.material == null:
			failures.append("ZombieRig '%s' missing per-entity ShaderMaterial." % zid)
		# Verify setup() cleanly resets shadow modulate & nested head debris helper works.
		rig.shadow_node.modulate = Color(1.0, 1.0, 1.0, 0.0)
		rig.setup(zd)
		if absf(rig.shadow_node.modulate.a - 1.0) > 0.01:
			failures.append("ZombieRig.setup() did not reset shadow_node.modulate for '%s'." % zid)
		if not rig.is_blender_atlas():
			var probe_debris: Node2D = Node2D.new()
			rig._copy_visual_subtree_for_debris(rig.torso_pivot, probe_debris)
			if rig.get_node_or_null("RigRoot/BodyPivot/TorsoPivot/MainSprite") == null and probe_debris.get_child_count() == 0:
				failures.append("ZombieRig '%s' missing painted MainSprite and fallback geometry." % zid)
			probe_debris.free()
		rig.free()
	print("[PASS] ZombieRig verified across all %d zombies." % EXPECTED_ZOMBIES.size())


func _test_projectile_sun_mower(holder: Node2D, failures: Array[String]) -> void:
	for proj_id: String in EXPECTED_PROJECTILES:
		var pv: ProjectileVisual = ProjectileVisual.new()
		holder.add_child(pv)
		pv.setup(proj_id, "ZOMBIE" if (proj_id == "zombie_pea" or proj_id == "zombie_cherry_pea") else "PLANT")
		if not pv.is_using_painted_sprite():
			failures.append("ProjectileVisual '%s' must render with its painted Sprite2D asset." % proj_id)
		pv._process(0.05)
		pv.free()

	var sun: SunOrbVisual = SunOrbVisual.new()
	holder.add_child(sun)
	sun.set_amount(5)
	sun.set_amount(25)
	sun.set_amount(50)
	sun._process(0.05)
	sun.play_collect_tween(Vector2(120.0, 54.0))
	sun.free()

	var mower: LawnMowerVisual = LawnMowerVisual.new()
	holder.add_child(mower)
	mower.set_active(false)
	mower._process(0.05)
	mower.set_active(true)
	mower._process(0.05)
	mower.free()

	var pf: PlantFoodVisual = PlantFoodVisual.new()
	holder.add_child(pf)
	pf._ready()
	pf._process(0.05)
	pf.play_collect_tween(Vector2(108.0, 960.0))
	pf.free()
	print("[PASS] ProjectileVisual (%d), SunOrbVisual, LawnMowerVisual, and PlantFoodVisual verified." % EXPECTED_PROJECTILES.size())


func _test_lawn_visuals(holder: Node2D, failures: Array[String]) -> void:
	var lawn: LawnVisuals = LawnVisuals.new()
	holder.add_child(lawn)
	lawn.configure_grid(Vector2(360.0, 175.0), Vector2(142.0, 175.0), 5, 9)
	lawn.set_tile_highlight(2, 4, "valid", "peashooter")
	lawn._process(0.05)
	lawn.set_tile_highlight(2, 4, "fusion", "pea_sunflower")
	lawn._process(0.05)
	lawn.set_tile_highlight(2, 4, "plant_food")
	lawn._process(0.05)
	lawn.set_tile_highlight(1, 3, "invalid")
	lawn.set_tile_highlight(0, 0, "shovel")
	lawn.clear_tile_highlight()
	if lawn.get_node_or_null("TileHighlightLayer/TileHighlightOverlay") == null:
		failures.append("LawnVisuals missing isolated TileHighlightOverlay child node.")
	var b_bounds: Rect2 = lawn.get_backdrop_world_bounds()
	if b_bounds.size.x < 2999.0 or b_bounds.size.y < 1479.0:
		failures.append("LawnVisuals backdrop bounds too small for 19.5:9 + 4:3 overscan: %s" % str(b_bounds))
	lawn.free()
	print("[PASS] LawnVisuals grid & all tile highlight states verified.")


func _test_procedural_icons(failures: Array[String]) -> void:
	var held_textures: Array[Texture2D] = []
	for pid: String in EXPECTED_PLANTS:
		var tex: Texture2D = ProceduralIconFactory.get_plant_icon(pid, 96)
		if tex == null or tex.get_width() <= 0 or tex.get_height() <= 0:
			failures.append("ProceduralIconFactory.get_plant_icon failed for '%s'." % pid)
		else:
			held_textures.append(tex)
			var cached: Texture2D = ProceduralIconFactory.get_plant_icon(pid, 96)
			if cached != tex:
				failures.append("Plant icon cache miss for '%s'." % pid)
		var painted_plant_path: String = "res://assets/art/plants/%s.png" % pid
		if not ResourceLoader.exists(painted_plant_path):
			failures.append("Missing painted plant sprite: %s" % painted_plant_path)

	for zid: String in EXPECTED_ZOMBIES:
		var ztex: Texture2D = ProceduralIconFactory.get_zombie_icon(zid, 96)
		if ztex == null or ztex.get_width() <= 0 or ztex.get_height() <= 0:
			failures.append("ProceduralIconFactory.get_zombie_icon failed for '%s'." % zid)
		else:
			held_textures.append(ztex)
		var painted_zombie_path: String = "res://assets/art/zombies/%s.png" % zid
		if not ResourceLoader.exists(painted_zombie_path):
			failures.append("Missing painted zombie sprite: %s" % painted_zombie_path)

	for ui_id: String in ["sun_orb", "plant_food_leaf", "shovel", "zombie_head", "lawn_mower", "flag"]:
		var utex: Texture2D = ProceduralIconFactory.get_ui_icon(ui_id, 96)
		if utex == null or utex.get_width() <= 0 or utex.get_height() <= 0:
			failures.append("ProceduralIconFactory.get_ui_icon failed for '%s'." % ui_id)
		else:
			held_textures.append(utex)

	for chrome_path: String in [
		"res://assets/art/ui/hud_seed_packet.png",
		"res://assets/art/ui/hud_seed_packet_selected.png",
		"res://assets/art/ui/hud_sun_bank.png",
		"res://assets/art/ui/hud_plant_food_tray.png",
		"res://assets/art/ui/hud_wave_bar.png",
		"res://assets/art/ui/hud_wood_plaque.png",
		"res://assets/art/ui/hud_btn_green.png",
		"res://assets/art/ui/hud_btn_gold.png",
		"res://assets/art/ui/hud_btn_wood.png",
		"res://assets/art/ui/hud_icon_pause.png",
		"res://assets/art/ui/hud_icon_fast_forward.png",
		"res://assets/art/ui/hud_icon_speaker.png",
		"res://assets/art/ui/hud_icon_almanac.png",
		"res://assets/art/vfx/vfx_muzzle_flash.png",
		"res://assets/art/vfx/vfx_dirt_crumbs.png",
	]:
		if not ResourceLoader.exists(chrome_path):
			failures.append("Missing PvZ2 HUD/VFX art asset: %s" % chrome_path)

	if not ResourceLoader.exists("res://assets/art/lawn/modern_day_lawn.png"):
		failures.append("Missing painted lawn backdrop: res://assets/art/lawn/modern_day_lawn.png")

	for ios_path: String in [
		"res://assets/ios/icon_120.png",
		"res://assets/ios/icon_152.png",
		"res://assets/ios/icon_167.png",
		"res://assets/ios/icon_180.png",
		"res://assets/ios/icon_1024.png",
		"res://assets/ios/launch_landscape.png",
	]:
		if not ResourceLoader.exists(ios_path):
			failures.append("Missing required iOS asset: %s" % ios_path)

	held_textures.clear()
	print("[PASS] ProceduralIconFactory, painted PvZ2 PNGs & iOS icon/launch assets verified.")


func _test_vfx_scenes_and_manager(holder: Node2D, failures: Array[String]) -> void:
	var vfx_mgr: VfxManager = VfxManager.new()
	holder.add_child(vfx_mgr)
	vfx_mgr.prewarm_common_presets()
	if vfx_mgr.get_cached_material_count() < 6:
		failures.append("VfxManager.prewarm_common_presets() must pre-cache shared ParticleProcessMaterials.")
	for path: String in EXPECTED_VFX_SCENES:
		if not ResourceLoader.exists(path):
			failures.append("Missing required VFX scene: %s" % path)
			continue
		vfx_mgr.spawn_vfx(path, Vector2(640.0, 360.0))

	vfx_mgr.spawn_sun_pop(Vector2(500.0, 300.0), 25)
	vfx_mgr.spawn_fusion_burst(Vector2(600.0, 400.0), false)
	vfx_mgr.spawn_fusion_burst(Vector2(620.0, 400.0), true)
	vfx_mgr.spawn_explosion(Vector2(700.0, 420.0), 210.0, false)
	vfx_mgr.spawn_explosion(Vector2(720.0, 420.0), 210.0, true)

	if vfx_mgr.get_child_count() < EXPECTED_VFX_SCENES.size() + 5:
		failures.append("VfxManager did not instantiate all expected VFX bursts.")

	var first_pea: BurstVfx = null
	for child: Node in vfx_mgr.get_children():
		if child is BurstVfx:
			var burst: BurstVfx = child as BurstVfx
			if burst.preset_id == "pea_splat" and first_pea == null:
				first_pea = burst
			burst._ready()
			burst._process(0.1)
			var p_node: Node = burst.get_node_or_null("Particles")
			if p_node is GPUParticles2D:
				var gp: GPUParticles2D = p_node as GPUParticles2D
				if gp.visibility_rect.size.x < 800.0 or gp.visibility_rect.size.y < 800.0:
					failures.append("BurstVfx '%s' visibility_rect too small." % burst.preset_id)
				if gp.process_material is ParticleProcessMaterial:
					var pm: ParticleProcessMaterial = gp.process_material as ParticleProcessMaterial
					if not pm.particle_flag_disable_z:
						failures.append("BurstVfx '%s' must enable particle_flag_disable_z." % burst.preset_id)

	# Verify A6 pooling: finishing pea_splat returns it to pool and next spawn reuses it with 0 allocations.
	if first_pea != null:
		var count_before: int = vfx_mgr.get_child_count()
		first_pea._process(1.5)
		vfx_mgr.spawn_vfx(VfxManager.SCENE_PEA_SPLAT, Vector2(720.0, 360.0))
		if vfx_mgr.get_pool_reuse_count() < 1 or vfx_mgr.get_child_count() != count_before:
			failures.append("VfxManager pooling failed to reuse finished pea_splat burst.")

	for child: Node in vfx_mgr.get_children():
		child.free()
	vfx_mgr.free()
	print("[PASS] All %d VFX .tscn scenes + VfxManager caching & pooling verified." % EXPECTED_VFX_SCENES.size())


func _test_sfx_synthesizer(holder: Node2D, failures: Array[String]) -> void:
	var sfx: SfxSynthesizer = SfxSynthesizer.new()
	holder.add_child(sfx)
	var names: PackedStringArray = sfx.get_available_clip_names()
	if names.size() < 15:
		failures.append("Expected >= 15 synthesized SFX clips, got %d." % names.size())
	for sfx_name: String in names:
		var clip: AudioStreamWAV = sfx.get_clip(sfx_name)
		if clip == null or clip.data.is_empty():
			failures.append("Synthesized SFX clip '%s' is empty or null." % sfx_name)
	# Ensure play_sfx no-ops silently in headless mode without error + mute state toggles cleanly.
	sfx.play_sfx("fusion")
	sfx.play_sfx("explosion")
	sfx.play_sfx("unknown_alias")
	sfx.set_muted(true)
	if not sfx.is_muted():
		failures.append("SfxSynthesizer.set_muted(true) failed.")
	sfx.set_muted(false)
	if sfx.is_muted():
		failures.append("SfxSynthesizer.set_muted(false) failed.")
	sfx.free()
	print("[PASS] SfxSynthesizer verified (%d 16-bit PCM WAV clips, silent in headless)." % names.size())


func _as_float(v: Variant) -> float:
	if v is float:
		return v as float
	if v is int:
		return float(v as int)
	return 0.0
