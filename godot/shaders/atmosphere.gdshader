shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, fog_disabled;
// Atmosphärenschein um den Planeten (leicht grössere, von innen gezeichnete Kugel).

uniform vec4 tint : source_color = vec4(0.27, 0.74, 0.81, 1.0);
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.5);

void fragment() {
	float f = clamp(dot(NORMAL, VIEW) * -1.0, 0.0, 1.0);
	float rim = pow(f, 3.0) * 1.2;
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float lit = clamp(dot(-wn, normalize(sun_dir)) * 0.7 + 0.5, 0.05, 1.0);
	ALBEDO = tint.rgb * rim * lit;
	ALPHA = clamp(rim * lit, 0.0, 1.0);
}
