shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
// Strahl (Lancer, Boss-Laser). mode 0 = gestrichelte Warnlinie, 1 = aktiver Strahl.

uniform vec4 tint : source_color = vec4(0.27, 0.74, 0.81, 1.0);
uniform float mode = 0.0;
uniform float fade = 1.0;
uniform float len = 20.0;
uniform float charge = 0.0;

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float along = UV.y * len;
	vec3 col;
	float a;
	if (mode < 0.5) {
		float dash = step(0.5, fract(along * 1.1 - TIME * 6.0));
		float pulse = 0.6 + 0.4 * sin(TIME * 40.0);
		a = smoothstep(1.0, 0.2, x) * dash * (0.25 + 0.6 * charge * pulse);
		col = tint.rgb * a * 3.0;
	} else {
		float wob = 0.9 + 0.1 * sin(TIME * 60.0 + along * 2.0);
		float core = smoothstep(0.17 * wob, 0.05, x);
		float halo = exp(-x * x * 6.0) * smoothstep(1.0, 0.8, x);
		float streak = 0.8 + 0.2 * sin(along * 5.0 - TIME * 50.0);
		a = clamp(core + halo * 0.75, 0.0, 1.0) * fade;
		col = (tint.rgb * halo * streak * 1.3 + vec3(1.0) * core * 1.8) * fade;
	}
	ALBEDO = col;
	ALPHA = a;
}
