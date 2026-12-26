class_name SafeAreaContainer
extends Control

## Hardware iOS SafeArea inset container.
## Must live inside an unpadded full-rect ViewportBounds Control (MOUSE_FILTER_IGNORE).
## Converts DisplayServer.get_display_safe_area() into local parent coordinates using
## ViewportBounds.get_screen_transform().affine_inverse() without ever double-scaling
## by DisplayServer.screen_get_scale().

## Optional extra logical-pixel inward margin (left, top, right, bottom).
@export var extra_padding: Vector4 = Vector4.ZERO

var _viewport_connected: bool = false
var _is_applying: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)
		_viewport_connected = true
	apply_safe_area()
	call_deferred(&"apply_safe_area")


func _exit_tree() -> void:
	if _viewport_connected:
		var vp: Viewport = get_viewport()
		if vp != null and vp.size_changed.is_connected(_on_viewport_size_changed):
			vp.size_changed.disconnect(_on_viewport_size_changed)
		_viewport_connected = false


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_WM_SIZE_CHANGED, NOTIFICATION_RESIZED:
			if is_inside_tree() and not _is_applying:
				apply_safe_area()


func _on_viewport_size_changed() -> void:
	apply_safe_area()


## Resolves the full local-to-screen transform including viewport stretch so
## embedded subwindows and stretched canvas_items viewports keep exact iOS insets.
static func resolve_parent_screen_transform(parent_control: Control, viewport: Viewport) -> Transform2D:
	if viewport != null and parent_control != null:
		return viewport.get_screen_transform() * parent_control.get_global_transform_with_canvas()
	if parent_control != null:
		return parent_control.get_screen_transform()
	if viewport != null:
		return viewport.get_screen_transform()
	return Transform2D.IDENTITY


## Pure math conversion from screen safe-area pixels to full-rect Control offsets:
##   Vector4(offset_left, offset_top, offset_right, offset_bottom)
## Matches Phase 1 Architecture §8.3 exactly:
##   offset_left   = ceilf(safe_origin.x)
##   offset_top    = ceilf(safe_origin.y)
##   offset_right  = floorf(safe_end.x) - parent_width
##   offset_bottom = floorf(safe_end.y) - parent_height
static func compute_safe_offsets(
	parent_size: Vector2,
	screen_transform: Transform2D,
	safe_area_pixels: Rect2i
) -> Vector4:
	if not parent_size.is_finite() or parent_size.x <= 0.0 or parent_size.y <= 0.0:
		return Vector4.ZERO
	if safe_area_pixels.size.x <= 0 or safe_area_pixels.size.y <= 0:
		return Vector4.ZERO
	if not screen_transform.is_finite() or is_zero_approx(screen_transform.determinant()):
		return Vector4.ZERO

	var inv_xform: Transform2D = screen_transform.affine_inverse()
	if not inv_xform.is_finite():
		return Vector4.ZERO

	var p0: Vector2 = inv_xform * Vector2(float(safe_area_pixels.position.x), float(safe_area_pixels.position.y))
	var p1: Vector2 = inv_xform * Vector2(float(safe_area_pixels.end.x), float(safe_area_pixels.end.y))
	if not p0.is_finite() or not p1.is_finite():
		return Vector4.ZERO

	var raw_min: Vector2 = Vector2(minf(p0.x, p1.x), minf(p0.y, p1.y))
	var raw_max: Vector2 = Vector2(maxf(p0.x, p1.x), maxf(p0.y, p1.y))

	var safe_origin: Vector2 = Vector2(
		clampf(raw_min.x, 0.0, parent_size.x),
		clampf(raw_min.y, 0.0, parent_size.y)
	)
	var safe_end: Vector2 = Vector2(
		clampf(raw_max.x, 0.0, parent_size.x),
		clampf(raw_max.y, 0.0, parent_size.y)
	)

	# Reject degenerate or stale safe rects during orientation transitions / offscreen moves.
	var usable_w: float = safe_end.x - safe_origin.x
	var usable_h: float = safe_end.y - safe_origin.y
	if usable_w < parent_size.x * 0.25 or usable_h < parent_size.y * 0.25:
		return Vector4.ZERO

	var left: float = maxf(0.0, ceilf(safe_origin.x))
	var top: float = maxf(0.0, ceilf(safe_origin.y))
	var right: float = minf(0.0, floorf(safe_end.x) - parent_size.x)
	var bottom: float = minf(0.0, floorf(safe_end.y) - parent_size.y)

	if parent_size.x - left + right <= 0.0 or parent_size.y - top + bottom <= 0.0:
		return Vector4.ZERO

	return Vector4(left, top, right, bottom)


func apply_safe_area() -> void:
	if _is_applying:
		return
	_is_applying = true

	var parent_control: Control = get_parent() as Control
	var vp: Viewport = get_viewport()
	var parent_size: Vector2 = Vector2.ZERO

	if parent_control != null:
		parent_size = parent_control.size
		if (parent_size.x <= 0.0 or parent_size.y <= 0.0) and vp != null:
			parent_size = vp.get_visible_rect().size
	elif vp != null:
		parent_size = vp.get_visible_rect().size

	var screen_xform: Transform2D = resolve_parent_screen_transform(parent_control, vp)
	var use_hardware_safe_area: bool = OS.has_feature("ios") or OS.has_feature("android") or OS.has_feature("macos")
	var safe_rect: Rect2i = DisplayServer.get_display_safe_area() if use_hardware_safe_area else Rect2i()
	var offsets: Vector4 = compute_safe_offsets(parent_size, screen_xform, safe_rect)

	var next_left: float = offsets.x + maxf(0.0, extra_padding.x)
	var next_top: float = offsets.y + maxf(0.0, extra_padding.y)
	var next_right: float = offsets.z - maxf(0.0, extra_padding.z)
	var next_bottom: float = offsets.w - maxf(0.0, extra_padding.w)

	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	if not is_equal_approx(offset_left, next_left):
		offset_left = next_left
	if not is_equal_approx(offset_top, next_top):
		offset_top = next_top
	if not is_equal_approx(offset_right, next_right):
		offset_right = next_right
	if not is_equal_approx(offset_bottom, next_bottom):
		offset_bottom = next_bottom

	_is_applying = false
