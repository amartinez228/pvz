shader_type canvas_item;

// Phase 0 verified PvZ Fusion hit-flash shader:
// _Brightness = clamp(15.0 * t + 1.0, 1.0, 4.0) over 0.2s.
// Always instantiate per-entity ShaderMaterial so unit hit-flashes isolate cleanly.

uniform float _Brightness : hint_range(1.0, 4.0) = 1.0;
uniform float _FlashMix : hint_range(0.0, 1.0) = 0.0;
uniform vec4 _TintColor : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float _AshAmount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 base = COLOR;
	vec3 lit = base.rgb * _Brightness;
	vec3 flashed = mix(lit, vec3(1.0, 1.0, 1.0), clamp(_FlashMix, 0.0, 1.0));
	vec3 tinted = flashed * _TintColor.rgb;
	vec3 ashed = mix(tinted, vec3(0.08, 0.07, 0.09), clamp(_AshAmount, 0.0, 1.0));
	COLOR = vec4(ashed, base.a * _TintColor.a);
}
