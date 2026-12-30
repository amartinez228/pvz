class_name BlenderCharacterAtlas
extends RefCounted

## Immutable SpriteFrames + per-frame socket anchor bundle loaded from a
## Blender 5.3.1 trimmed sprite-sheet export (animations.json + atlas_XX.png).

var character_id: String = ""
var category: String = "plant"
var canvas: Vector2 = Vector2(168.0, 168.0)
var pivot: Vector2 = Vector2(84.0, 145.0)
var ground_offset: Vector2 = Vector2(0.0, 42.0)
var runtime_scale: float = 0.75
var default_action: String = "Idle"
var sprite_frames: SpriteFrames = null
var action_anchors: Dictionary = {}
var estimated_astc_mib: float = 0.0
var page_textures: Array[Texture2D] = []


func has_action(action_name: StringName) -> bool:
	return sprite_frames != null and sprite_frames.has_animation(action_name) and sprite_frames.get_frame_count(action_name) > 0


func get_anchor_offset(action_name: String, frame_index: int, socket_name: String) -> Variant:
	var frames_raw: Variant = action_anchors.get(action_name, null)
	if not (frames_raw is Array):
		return null
	var frames_arr: Array = frames_raw
	if frame_index < 0 or frame_index >= frames_arr.size():
		return null
	var entry_raw: Variant = frames_arr[frame_index]
	if not (entry_raw is Dictionary):
		return null
	var entry_dict: Dictionary = entry_raw
	if not entry_dict.has(socket_name):
		return null
	var pos_raw: Variant = entry_dict.get(socket_name, null)
	if pos_raw is Vector2:
		return pos_raw as Vector2
	return null
