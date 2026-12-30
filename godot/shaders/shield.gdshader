shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, fog_disabled;
// Schutzschild: Fresnel-Rand mit wanderndem Wabenschimmer.

uniform vec4 tint : source_color = vec4(0.27, 0.74, 0.81, 1.0);
uniform float energy = 1.6;

void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	float bands = 0.75 + 0.25 * sin(UV.y * 60.0 - TIME * 6.0);
	float pulse = 0.8 + 0.2 * sin(TIME * 8.0);
	float a = (f * bands + 0.05) * pulse;
	ALBEDO = tint.rgb * a * energy;
	ALPHA = clamp(a, 0.0, 1.0);
}
