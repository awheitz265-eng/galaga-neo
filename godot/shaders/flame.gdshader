shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
// Triebwerksflamme: flaches Quad, spitz zulaufend, flackernd.

uniform vec4 tint : source_color = vec4(0.94, 0.49, 0.0, 1.0);
uniform float power = 1.0;

void fragment() {
	float v = UV.y;
	float w = mix(0.9, 0.05, v) * (0.85 + 0.15 * sin(TIME * 70.0 + v * 20.0));
	float x = abs(UV.x - 0.5) * 2.0 / w;
	float a = smoothstep(1.0, 0.2, x) * (1.0 - v) * smoothstep(0.0, 0.08, v);
	float core = smoothstep(0.5, 0.0, x) * (1.0 - v) * (1.0 - v);
	ALBEDO = (tint.rgb * a * 2.4 + vec3(1.0) * core * 1.6) * power;
	ALPHA = clamp(a + core, 0.0, 1.0);
}
