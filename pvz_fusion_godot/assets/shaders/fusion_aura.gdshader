shader_type canvas_item;

// Golden shimmering glow & pulse aura for fusion targets, hybrid plants, and ghost previews.
// _Mode: 0 = fusion tile frame, 1 = radial hybrid aura halo, 2 = ghost shimmer tint.
// Strictly Vulkan/Metal GLSL ES 3.0 safe (quadratic exp falloff, monotonic smoothstep, guarded atan).

uniform vec4 _AuraColor : source_color = vec4(1.0, 0.84, 0.20, 1.0);
uniform vec4 _CoreColor : source_color = vec4(1.0, 0.98, 0.72, 1.0);
uniform float _PulseSpeed : hint_range(0.5, 10.0) = 3.8;
uniform float _Intensity : hint_range(0.0, 3.0) = 1.2;
uniform float _RimWidth : hint_range(0.02, 0.45) = 0.14;
uniform float _ShimmerSpeed : hint_range(0.0, 8.0) = 2.6;
uniform float _GhostAlpha : hint_range(0.0, 1.0) = 1.0;
uniform int _Mode : hint_range(0, 2) = 0;

void fragment() {
	float pulse = 0.5 + 0.5 * sin(TIME * _PulseSpeed);

	if (_Mode == 0) {
		// Fusion target tile highlight frame with animated diagonal shimmer.
		vec2 edge = min(UV, vec2(1.0) - UV);
		float min_edge = min(edge.x, edge.y);
		float border = 1.0 - smoothstep(_RimWidth * 0.25, _RimWidth, min_edge);
		float outer_fade = smoothstep(0.0, 0.03, min_edge);
		float diag = fract((UV.x + UV.y) * 0.75 - TIME * _ShimmerSpeed * 0.35);
		float d = (diag - 0.5) * 9.0;
		float shimmer = exp(-(d * d));
		float fill_alpha = (0.16 + 0.10 * pulse + 0.16 * shimmer) * outer_fade;
		float border_alpha = border * (0.72 + 0.28 * pulse);
		float alpha = clamp(max(fill_alpha, border_alpha), 0.0, 0.96) * _GhostAlpha;
		vec3 col = mix(_AuraColor.rgb, _CoreColor.rgb, clamp(border * 0.65 + shimmer * 0.55, 0.0, 1.0));
		COLOR = vec4(col * _Intensity, alpha * COLOR.a);
	} else if (_Mode == 1) {
		// Soft radial golden halo with rotating starburst rays for hybrid plants.
		vec2 centered = (UV - vec2(0.5)) * 2.0;
		float dist = length(centered);
		float angle = dist > 0.0001 ? atan(centered.y, centered.x) : 0.0;
		float rays = 0.5 + 0.5 * sin(angle * 8.0 + TIME * _ShimmerSpeed);
		float r = (dist - (0.64 + 0.06 * pulse)) * 5.2;
		float ring = exp(-(r * r));
		float core_falloff = 1.0 - smoothstep(0.15, 1.0, dist);
		float outer_mask = 1.0 - smoothstep(0.78, 1.0, dist);
		float core = core_falloff * (0.28 + 0.14 * pulse);
		float mask = clamp((core + ring * (0.55 + 0.35 * rays)) * outer_mask, 0.0, 1.0);
		vec3 col = mix(_AuraColor.rgb, _CoreColor.rgb, clamp(ring * 0.6 + rays * 0.25, 0.0, 1.0));
		COLOR = vec4(col * _Intensity, mask * _AuraColor.a * _GhostAlpha * COLOR.a);
	} else {
		// Ghost preview shimmer tint over polygon/sprite or trimmed AtlasTexture geometry.
		// Uses SCREEN_UV so trimmed sprite-sheet frames never show UV shimmer jumps.
		vec4 base = COLOR;
		float sweep = 0.5 + 0.5 * sin((SCREEN_UV.x * 26.0 - SCREEN_UV.y * 16.0) + TIME * _ShimmerSpeed * 1.5);
		vec3 tint = mix(_AuraColor.rgb, _CoreColor.rgb, 0.35 + 0.45 * sweep);
		vec3 out_rgb = mix(base.rgb, base.rgb * tint * _Intensity, 0.55 + 0.20 * pulse);
		COLOR = vec4(out_rgb, base.a * _GhostAlpha);
	}
}
