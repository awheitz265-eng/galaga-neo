shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
// Druckwelle: Ring, der nach aussen läuft und dabei dünner wird.

uniform vec4 tint : source_color = vec4(1.0);
uniform float progress = 0.0;
uniform float energy = 2.4;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p);
	float r = 0.2 + progress * 0.75;
	float w = mix(0.11, 0.025, progress);
	float a = smoothstep(w, 0.0, abs(d - r));
	float inner = smoothstep(r, 0.0, d) * 0.12 * (1.0 - progress);
	float k = (a + inner) * (1.0 - progress);
	ALBEDO = mix(tint.rgb, vec3(1.0), a * 0.35) * k * energy;
	ALPHA = clamp(k, 0.0, 1.0);
}
